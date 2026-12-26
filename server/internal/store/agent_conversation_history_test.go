package store

import (
	"context"
	"errors"
	"sync"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

func say(t *testing.T, st *Store, userID, convID uuid.UUID, text string) {
	t.Helper()
	if _, err := st.InsertAgentMessage(context.Background(), userID, convID, "user", text, nil, nil, nil); err != nil {
		t.Fatal(err)
	}
}

func newChat(t *testing.T, st *Store, userID, prdID uuid.UUID, locale string) *AgentConversation {
	t.Helper()
	conv, err := st.NewConversationForPrd(context.Background(), userID, prdID, locale)
	if err != nil {
		t.Fatal(err)
	}
	return conv
}

func TestChats_TheLastUsedOneIsCurrent(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	u, first := mkConversation(t, st)
	say(t, st, u.ID, first.ID, "hello")
	second := newChat(t, st, u.ID, first.PrdID, "en")
	current := func(want uuid.UUID, when string) {
		t.Helper()
		got, err := st.GetLatestConversationForPrd(ctx, first.PrdID, u.ID)
		if err != nil || got.ID != want {
			t.Fatalf("%s: current chat = %+v, %v; want %s", when, got, err, want)
		}
	}
	if second.ID == first.ID {
		t.Fatal("a used chat was handed back as a new one")
	}
	current(second.ID, "an empty new chat")
	say(t, st, u.ID, first.ID, "back here")
	current(first.ID, "after writing in the old chat")

	list, err := st.ListConversationsForPrd(ctx, u.ID, first.PrdID, nil)
	if err != nil || len(list) != 2 || list[0].ID != first.ID || list[0].FirstMessage != "hello" || !list[1].LastMessageAt.Equal(list[1].CreatedAt) {
		t.Fatalf("list = %+v, %v", list, err)
	}
}

func TestChats_NewReusesOnlyAnEmptyActiveCurrentChat(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	u, conv := mkConversation(t, st)
	say(t, st, u.ID, conv.ID, "used")

	ids := make([]uuid.UUID, 2)
	var wg sync.WaitGroup
	for i := range ids {
		wg.Add(1)
		go func() {
			defer wg.Done()
			c, err := st.NewConversationForPrd(ctx, u.ID, conv.PrdID, "zh")
			if err != nil {
				t.Error(err)
				return
			}
			ids[i] = c.ID
		}()
	}
	wg.Wait()
	list, err := st.ListConversationsForPrd(ctx, u.ID, conv.PrdID, nil)
	if err != nil || len(list) != 2 || ids[0] != ids[1] {
		t.Fatalf("two New calls at once gave %v and %d chats (%v), want one new chat", ids, len(list), err)
	}
	if again := newChat(t, st, u.ID, conv.PrdID, "en-US"); again.ID != ids[0] || again.Locale != LocaleEN {
		t.Fatalf("the empty chat came back as %+v, want the same one in English", again)
	}
	if err := st.CompleteConversation(ctx, u.ID, ids[0]); err != nil {
		t.Fatal(err)
	}
	if after := newChat(t, st, u.ID, conv.PrdID, "en"); after.ID == ids[0] {
		t.Fatal("a finished chat was handed back as a new one")
	}
}

func TestChats_DeleteTakesTheTextAndKeepsTheDailyCount(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	u, conv := mkConversation(t, st)
	note := "note"
	if err := st.SaveAgentState(ctx, u.ID, conv.ID, 0, coachStep("reply"), map[string]*string{"a.md": &note}); err != nil {
		t.Fatal(err)
	}
	if _, err := st.DraftSection(ctx, u.ID, conv.ID, conv.PrdID, "goals", "goal", "", nil, false); err != nil {
		t.Fatal(err)
	}
	mkRun := func() uuid.UUID {
		run, err := st.CreateAIRun(ctx, conv.WorkspaceID, &conv.ID, u.ID, "secret question")
		if err != nil {
			t.Fatal(err)
		}
		return run.ID
	}
	done, running, failed := mkRun(), mkRun(), mkRun()
	if err := st.MarkAIRunSucceeded(ctx, u.ID, done, "secret answer"); err != nil {
		t.Fatal(err)
	}
	// A provider's refusal can quote the message.
	if err := st.MarkAIRunFailed(ctx, u.ID, failed, "bad request: secret question"); err != nil {
		t.Fatal(err)
	}
	before, err := st.CheckRateLimit(ctx, u.ID)
	if err != nil {
		t.Fatal(err)
	}

	if err := st.DeleteConversation(ctx, mkUser(t, st).ID, conv.ID); !errors.Is(err, ErrNotFound) {
		t.Fatalf("another user's delete = %v, want ErrNotFound", err)
	}
	if err := st.DeleteConversation(ctx, u.ID, conv.ID); err != nil {
		t.Fatal(err)
	}
	if err := st.MarkAIRunSucceeded(ctx, u.ID, running, "late secret"); err != nil {
		t.Fatal(err)
	}
	if err := st.MarkAIRunFailed(ctx, u.ID, running, "late secret"); err != nil {
		t.Fatal(err)
	}

	for id, want := range map[uuid.UUID]string{done: "succeeded", running: "failed", failed: "failed"} {
		var prompt, status string
		var response, failure *string
		err := st.withUserContext(ctx, u.ID, func(tx pgx.Tx) error {
			return tx.QueryRow(ctx, `SELECT prompt, response, error_message, status FROM insideout.ai_runs WHERE id = $1`, id).Scan(&prompt, &response, &failure, &status)
		})
		if err != nil || prompt != "" || response != nil || failure != nil || status != want {
			t.Errorf("run = %q, %v, %v, %q, %v; want no text and %s", prompt, response, failure, status, err, want)
		}
	}
	if after, err := st.CheckRateLimit(ctx, u.ID); err != nil || after.CurrentCount != before.CurrentCount || after.CurrentCount != 3 {
		t.Errorf("messages counted: %+v before, %+v after (%v), want 3 both times", before, after, err)
	}
	if n := chatRowsLeft(t, conv.ID); n != 0 {
		t.Errorf("%d rows of the chat are left", n)
	}
	if prd, err := st.GetPrdForMember(ctx, conv.PrdID, u.ID); err != nil || prd.Sections["goals"] != "goal" {
		t.Errorf("deleting the chat changed the PRD: %+v, %v", prd, err)
	}
	if err := st.DeleteConversation(ctx, u.ID, conv.ID); !errors.Is(err, ErrNotFound) {
		t.Errorf("a second delete = %v, want ErrNotFound", err)
	}
}

func TestChats_ErasureAndRetentionTakeTheWriteRecords(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	for name, remove := range map[string]func(u *User, conv *AgentConversation) error{
		"account erasure": func(u *User, _ *AgentConversation) error { return st.EraseUser(ctx, u.ID) },
		"deleting it":     func(u *User, conv *AgentConversation) error { return st.DeleteConversation(ctx, u.ID, conv.ID) },
		"one-year purge": func(u *User, conv *AgentConversation) error {
			ageConversation(t, st, u.ID, conv.ID, 400, true)
			_, err := st.ReapStaleAIRuns(ctx, 10*time.Minute)
			return err
		},
	} {
		u, conv := mkConversation(t, st)
		if err := st.SaveAgentState(ctx, u.ID, conv.ID, 0, coachStep("reply"), nil); err != nil {
			t.Fatal(err)
		}
		if _, err := st.DraftSection(ctx, u.ID, conv.ID, conv.PrdID, "goals", "goal", "", nil, false); err != nil {
			t.Fatal(err)
		}
		if err := st.StartPrdReview(ctx, u.ID, conv.PrdID, conv.ID, 1); err != nil {
			t.Fatal(err)
		}
		if err := st.FinishPrdReview(ctx, u.ID, conv.ID, []ReviewFinding{{ID: "f1", Section: "goals", Issue: "secret"}}); err != nil {
			t.Fatal(err)
		}
		if n := chatRowsLeft(t, conv.ID); n != 3 { // the control: chat, step, write
			t.Fatalf("%s: %d rows before, want 3", name, n)
		}
		if err := remove(u, conv); err != nil {
			t.Fatalf("%s: %v", name, err)
		}
		if n := chatRowsLeft(t, conv.ID); n != 0 {
			t.Errorf("%s left %d rows of the chat", name, n)
		}
		if n := ownerCount(t, rvStoreDbOwnerStore(t), `SELECT count(*) FROM insideout.prd_reviews WHERE user_id = $1 AND findings IS NOT NULL`, u.ID); n != 0 {
			t.Errorf("%s left the text of %d reviews", name, n)
		}
	}
}

// chatRowsLeft counts what is stored of a chat, seen past row-level security.
func chatRowsLeft(t *testing.T, convID uuid.UUID) int {
	t.Helper()
	return ownerCount(t, rvStoreDbOwnerStore(t), `
		SELECT (SELECT count(*) FROM insideout.agent_conversations WHERE id = $1)
		     + (SELECT count(*) FROM insideout.agent_messages WHERE conversation_id = $1)
		     + (SELECT count(*) FROM insideout.agent_files WHERE conversation_id = $1)
		     + (SELECT count(*) FROM insideout.agent_prd_writes WHERE conversation_id = $1)`, convID)
}

func TestCoachLocale_OutlivesTheChatsOnThePrd(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	u, conv := mkConversation(t, st)
	want := func(when, locale string) {
		t.Helper()
		if got, err := st.CoachLocale(ctx, u.ID, conv.PrdID); err != nil || got != locale {
			t.Fatalf("%s: CoachLocale = %q, %v; want %s", when, got, err, locale)
		}
	}
	idea, err := st.CreateIdea(ctx, u.ID, conv.WorkspaceID, "another", "")
	if err != nil {
		t.Fatal(err)
	}
	other, otherConv, err := st.ConvertIdea(ctx, u.ID, idea.ID)
	if err != nil {
		t.Fatal(err)
	}
	newChat(t, st, u.ID, other.ID, "en") // the empty chat of the other PRD, now English
	want("a newer chat elsewhere does not win", LocaleZH)
	if err := st.DeleteConversation(ctx, u.ID, conv.ID); err != nil {
		t.Fatal(err)
	}
	want("after the PRD's last chat is gone", LocaleEN)
	if err := st.DeleteConversation(ctx, u.ID, otherConv.ID); err != nil {
		t.Fatal(err)
	}
	want("without any chat", LocaleZH)
}

func TestAgentState_FullChatRefusesEvenAnEmptySave(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	u, conv := mkConversation(t, st)
	err := st.withUserContext(ctx, u.ID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `
			INSERT INTO insideout.agent_messages (conversation_id, role, content, step, payload)
			SELECT $1, 'user', 'x', n, '{}'::jsonb FROM generate_series(0, $2) n`, conv.ID, maxAgentSteps-2)
		return err
	})
	if err != nil {
		t.Fatal(err)
	}
	save := func(after, n int) error {
		return st.SaveAgentState(ctx, u.ID, conv.ID, after, steps(make([]string, n)...), nil)
	}
	if err := save(maxAgentSteps-1, 0); err != nil {
		t.Fatalf("an empty save with one place left: %v", err)
	}
	if err := save(maxAgentSteps-1, 2); !errors.Is(err, ErrChatFull) {
		t.Fatalf("two steps for one place: %v, want ErrChatFull", err)
	}
	if err := save(maxAgentSteps-1, 1); err != nil {
		t.Fatalf("the last step: %v", err)
	}
	if err := save(maxAgentSteps, 0); !errors.Is(err, ErrChatFull) {
		t.Fatalf("an empty save on a full chat: %v, want ErrChatFull", err)
	}
	if err := save(0, 0); !errors.Is(err, ErrConflict) {
		t.Fatalf("a stale tab on a full chat: %v, want ErrConflict", err)
	}
}
