package store

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"sync"
	"testing"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

func mkConversation(t *testing.T, st *Store) (*User, *AgentConversation) {
	t.Helper()
	ctx := context.Background()
	u := mkUser(t, st)
	ws, err := st.CreateWorkspace(ctx, u.ID, "Agent state", "")
	if err != nil {
		t.Fatal(err)
	}
	idea, err := st.CreateIdea(ctx, u.ID, ws.ID, "idea", "")
	if err != nil {
		t.Fatal(err)
	}
	_, conv, err := st.ConvertIdea(ctx, u.ID, idea.ID)
	if err != nil {
		t.Fatal(err)
	}
	return u, conv
}

func steps(texts ...string) []AgentStep {
	out := make([]AgentStep, len(texts))
	for i, s := range texts {
		out[i] = AgentStep{Role: "user", Content: s, Payload: json.RawMessage(fmt.Sprintf(`{"role":"user","content":%q}`, s))}
	}
	return out
}

func TestAgentState_SavesAndRestoresInOrder(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	u, conv := mkConversation(t, st)
	note, gone := "draft", "temp"
	if err := st.SaveAgentState(ctx, u.ID, conv.ID, 0, steps("one", "two"), map[string]*string{"notes/a.md": &note, "b.md": &gone}); err != nil {
		t.Fatal(err)
	}
	if err := st.SaveAgentState(ctx, u.ID, conv.ID, 2, steps("three"), map[string]*string{"b.md": nil}); err != nil {
		t.Fatal(err)
	}
	got, err := st.GetAgentState(ctx, u.ID, conv.ID)
	if err != nil {
		t.Fatal(err)
	}
	if len(got.Messages) != 3 || !strings.Contains(string(got.Messages[2]), "three") {
		t.Fatalf("messages = %s", got.Messages)
	}
	if len(got.Files) != 1 || got.Files["notes/a.md"] != "draft" {
		t.Fatalf("files = %v", got.Files)
	}
	msgs, err := st.ListAgentMessages(ctx, u.ID, conv.ID)
	if err != nil || len(msgs) != 3 || msgs[0].Content != "one" || msgs[2].Content != "three" {
		t.Fatalf("the transcript is not in order: %+v, %v", msgs, err)
	}
}

func TestAgentState_RefusesAStaleTabAndSavesNothingOfIt(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	u, conv := mkConversation(t, st)
	var wg sync.WaitGroup
	errs := make([]error, 8)
	for i := range errs {
		wg.Add(1)
		go func() {
			defer wg.Done()
			body := fmt.Sprint("tab ", i)
			errs[i] = st.SaveAgentState(ctx, u.ID, conv.ID, 0, steps(body, body), map[string]*string{body: &body})
		}()
	}
	wg.Wait()
	won := 0
	for _, err := range errs {
		if err == nil {
			won++
		} else if !errors.Is(err, ErrConflict) {
			t.Errorf("a losing tab got %v, want ErrConflict", err)
		}
	}
	got, err := st.GetAgentState(ctx, u.ID, conv.ID)
	if err != nil {
		t.Fatal(err)
	}
	if won != 1 || len(got.Messages) != 2 || len(got.Files) != 1 {
		t.Fatalf("%d tabs won, %d messages, %d files; want 1, 2, 1", won, len(got.Messages), len(got.Files))
	}
}

func TestAgentState_BelongsToItsOwner(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	u, conv := mkConversation(t, st)
	secret := "private"
	if err := st.SaveAgentState(ctx, u.ID, conv.ID, 0, steps("mine"), map[string]*string{"a": &secret}); err != nil {
		t.Fatal(err)
	}
	other := mkUser(t, st)
	if got, err := st.GetAgentState(ctx, other.ID, conv.ID); !errors.Is(err, ErrNotFound) {
		t.Fatalf("another user reads %+v, %v, want ErrNotFound", got, err)
	}
	if err := st.SaveAgentSummary(ctx, other.ID, conv.ID, 0, 1, "theirs"); !errors.Is(err, ErrConflict) {
		t.Fatalf("another user's summary = %v, want it refused", err)
	}
	if err := st.SaveAgentState(ctx, other.ID, conv.ID, 1, steps("theirs"), nil); !errors.Is(err, ErrNotFound) {
		t.Fatalf("another user's save = %v, want ErrNotFound", err)
	}
	// The table's own policy, without the store's owner check in front of it.
	err := st.withUserContext(ctx, other.ID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `INSERT INTO insideout.agent_files (conversation_id, path, content) VALUES ($1, 'x', 'x')`, conv.ID)
		return err
	})
	if err == nil {
		t.Fatal("another user wrote a file past row-level security")
	}
}

func TestAgentState_Bounds(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	u, conv := mkConversation(t, st)
	big, full, many := strings.Repeat("x", 65537), map[string]*string{}, map[string]*string{}
	chunk, tiny := strings.Repeat("x", 65536), "x"
	for i := range 17 {
		full[fmt.Sprint(i)] = &chunk
	}
	for i := range maxAgentFiles + 1 {
		many[fmt.Sprint(i)] = &tiny
	}
	for name, files := range map[string]map[string]*string{"one big file": {"a": &big}, "too many bytes": full, "too many files": many} {
		if err := st.SaveAgentState(ctx, u.ID, conv.ID, 0, nil, files); !errors.Is(err, ErrValidation) {
			t.Errorf("%s: %v, want ErrValidation", name, err)
		}
	}
	nul := []AgentStep{{Role: "user", Payload: json.RawMessage(`{"role":"user","content":"a\u0000b"}`)}}
	if err := st.SaveAgentState(ctx, u.ID, conv.ID, 0, nul, nil); !errors.Is(err, ErrValidation) {
		t.Errorf("a NUL character: %v, want ErrValidation", err)
	}
	if got, err := st.GetAgentState(ctx, u.ID, conv.ID); err != nil || len(got.Files)+len(got.Messages) != 0 {
		t.Errorf("a refused save left %+v, %v", got, err)
	}
}

func TestRateLimit_HundredADay(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	u, conv := mkConversation(t, st)
	add := func(n int, age string) {
		t.Helper()
		err := st.withUserContext(ctx, u.ID, func(tx pgx.Tx) error {
			_, err := tx.Exec(ctx, `
				INSERT INTO insideout.ai_runs (workspace_id, user_id, prompt, created_at)
				SELECT $1, $2, 'x', now() - $3::interval FROM generate_series(1, $4)`, conv.WorkspaceID, u.ID, age, n)
			return err
		})
		if err != nil {
			t.Fatal(err)
		}
	}
	add(50, "25 hours")
	add(99, "20 hours")
	if rl, err := st.CheckRateLimit(ctx, u.ID); err != nil || !rl.Allowed {
		t.Fatalf("99 messages in the last day: %+v, %v; want allowed", rl, err)
	}
	add(1, "2 hours")
	rl, err := st.CheckRateLimit(ctx, u.ID)
	if err != nil || rl.Allowed || rl.MaxRequests != 100 || rl.RetryAfterSeconds < 3*3600 || rl.RetryAfterSeconds > 4*3600+1 {
		t.Fatalf("100 messages in the last day: %+v, %v; want refused for about 4 hours", rl, err)
	}
	if rl, err := st.CheckRateLimit(ctx, uuid.New()); err != nil || !rl.Allowed {
		t.Fatalf("someone else is limited too: %+v, %v", rl, err)
	}
}
