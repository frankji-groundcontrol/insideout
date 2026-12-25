package store

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

func mkImages(t *testing.T, st *Store, userID, convID uuid.UUID, n int) []uuid.UUID {
	t.Helper()
	ids := make([]uuid.UUID, n)
	for i := range ids {
		img, err := st.InsertAgentImage(context.Background(), userID, convID, []byte{0xFF, 0, '\'', '\\', byte(i)}, 10+i, 20)
		if err != nil {
			t.Fatal(err)
		}
		ids[i] = img.ID
	}
	return ids
}

// pictureStep is a user message with pictures and no text.
func pictureStep(ids ...uuid.UUID) []AgentStep {
	images := make([]AgentImage, len(ids))
	for i, id := range ids {
		images[i].ID = id
	}
	b, _ := json.Marshal(images)
	return []AgentStep{{Role: "user", Images: ids, Payload: json.RawMessage(fmt.Sprintf(`{"role":"user","content":"","images":%s}`, b))}}
}

// bothPoolModes is the store as it is, and as it is behind a pgbouncer.
func bothPoolModes(t *testing.T) map[string]*Store {
	t.Helper()
	direct := newTestStore(t)
	cfg := direct.Pool.Config()
	cfg.ConnConfig.DefaultQueryExecMode = pgx.QueryExecModeSimpleProtocol // what pgbouncer=true sets
	pool, err := pgxpool.NewWithConfig(context.Background(), cfg)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)
	return map[string]*Store{"direct": direct, "pgbouncer": {Pool: pool}}
}

func TestAgentImages_AreSentOnceWithAMessageInBothPoolModes(t *testing.T) {
	for name, st := range bothPoolModes(t) {
		t.Run(name, func(t *testing.T) {
			ctx := context.Background()
			u, conv := mkConversation(t, st)
			ids := mkImages(t, st, u.ID, conv.ID, 3)
			got, err := st.GetAgentImages(ctx, u.ID, conv.ID, append([]uuid.UUID{uuid.New()}, ids...))
			if err != nil || len(got) != 3 || string(got[ids[1]]) != string([]byte{0xFF, 0, '\'', '\\', 1}) {
				t.Fatalf("read back %v, %v", got, err)
			}
			if err := st.SaveAgentState(ctx, u.ID, conv.ID, 0, pictureStep(ids[1], ids[0]), nil); err != nil {
				t.Fatal(err)
			}
			for what, bad := range map[string][]uuid.UUID{"sent before": {ids[2], ids[0]}, "unknown": {uuid.New()}} {
				if err := st.SaveAgentState(ctx, u.ID, conv.ID, 1, pictureStep(bad...), nil); !errors.Is(err, ErrPictureGone) {
					t.Errorf("a picture %s: %v, want ErrPictureGone", what, err)
				}
			}
			msgs, err := st.ListAgentMessages(ctx, u.ID, conv.ID)
			if err != nil || len(msgs) != 1 || len(msgs[0].Images) != 2 || msgs[0].Images[0] != (AgentImage{ids[1], 11, 20}) || msgs[0].Images[1].ID != ids[0] {
				t.Fatalf("the transcript shows %+v, %v; want the two pictures as they were ordered", msgs, err)
			}
			h, err := st.GetChatHistory(ctx, u.ID, conv.ID)
			if err != nil || len(h.Messages) != 1 || len(h.Messages[0].Images) != 2 || h.Messages[0].Said() != "[2 picture(s)]" {
				t.Fatalf("the phone coach's history is %+v, %v", h, err)
			}
		})
	}
}

func TestAgentImages_BelongToTheirOwner(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	u, conv := mkConversation(t, st)
	ids := mkImages(t, st, u.ID, conv.ID, 1)
	other, theirs := mkConversation(t, st)
	if got, err := st.GetAgentImages(ctx, other.ID, conv.ID, ids); err != nil || len(got) != 0 {
		t.Fatalf("another user reads %v, %v", got, err)
	}
	if _, err := st.InsertAgentImage(ctx, other.ID, conv.ID, []byte("x"), 1, 1); !errors.Is(err, ErrNotFound) {
		t.Fatalf("another user's upload = %v, want ErrNotFound", err)
	}
	if err := st.SaveAgentState(ctx, other.ID, theirs.ID, 0, pictureStep(ids...), nil); !errors.Is(err, ErrPictureGone) {
		t.Fatalf("another user sends the picture: %v, want ErrPictureGone", err)
	}
	// The table's own policy, without the store's owner check in front of it.
	if err := st.withUserContext(ctx, other.ID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `INSERT INTO insideout.agent_images (conversation_id, data, width, height) VALUES ($1, 'x', 1, 1)`, conv.ID)
		return err
	}); err == nil {
		t.Fatal("another user stored a picture past row-level security")
	}
	if err := st.DeleteConversation(ctx, u.ID, conv.ID); err != nil {
		t.Fatal(err)
	}
	if ownerImages(t, st, u.ID) != 0 {
		t.Fatal("deleting the chat left its picture")
	}
}

func ownerImages(t *testing.T, st *Store, userID uuid.UUID) (n int) {
	t.Helper()
	if err := st.withUserContext(context.Background(), userID, func(tx pgx.Tx) error {
		return tx.QueryRow(context.Background(), `SELECT count(*) FROM insideout.agent_images`).Scan(&n)
	}); err != nil {
		t.Fatal(err)
	}
	return n
}

func TestAgentImages_QuotaHoldsForParallelUploads(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	u, conv := mkConversation(t, st)
	const mib = 1 << 20
	if err := st.withUserContext(ctx, u.ID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `
			INSERT INTO insideout.agent_images (conversation_id, data, width, height)
			SELECT $1, decode(repeat('00', $2::int), 'hex'), 1, 1 FROM generate_series(1, $3::int)`, conv.ID, mib, maxImageBytes/mib-1)
		return err
	}); err != nil {
		t.Fatal(err)
	}
	last := []byte(strings.Repeat("x", mib))
	errs := make([]error, 4)
	var wg sync.WaitGroup
	for i := range errs {
		wg.Go(func() { _, errs[i] = st.InsertAgentImage(ctx, u.ID, conv.ID, last, 1, 1) })
	}
	wg.Wait()
	stored := 0
	for _, err := range errs {
		if err == nil {
			stored++
		} else if !errors.Is(err, ErrPictureQuota) {
			t.Errorf("an upload over the quota: %v, want ErrPictureQuota", err)
		}
	}
	if stored != 1 {
		t.Errorf("%d of 4 parallel uploads took the last free space, want 1", stored)
	}
	if err := st.DeleteConversation(ctx, u.ID, conv.ID); err != nil { // frees 50 MB of the test database
		t.Fatal(err)
	}
}

func TestReaper_DeletesPicturesNeverSent(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	u, conv := mkConversation(t, st)
	ids := mkImages(t, st, u.ID, conv.ID, 3) // sent, unsent and old, unsent and new
	if err := st.SaveAgentState(ctx, u.ID, conv.ID, 0, pictureStep(ids[0]), nil); err != nil {
		t.Fatal(err)
	}
	owner := os.Getenv("DATABASE_OWNER_URL") // the app may not change created_at
	if owner == "" {
		t.Skip("DATABASE_OWNER_URL not set")
	}
	audit, err := Open(ctx, owner)
	if err != nil {
		t.Fatal(err)
	}
	defer audit.Close()
	if err := audit.withUserContext(ctx, u.ID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `UPDATE insideout.agent_images SET created_at = now() - interval '25 hours' WHERE id = ANY($1::uuid[])`, ids[:2])
		return err
	}); err != nil {
		t.Fatal(err)
	}
	if _, err := st.ReapStaleAIRuns(ctx, 10*time.Minute); err != nil {
		t.Fatal(err)
	}
	left, err := st.GetAgentImages(ctx, u.ID, conv.ID, ids)
	if err != nil || len(left) != 2 || left[ids[1]] != nil {
		t.Fatalf("%d pictures left, the expired one among them: %v (%v)", len(left), left[ids[1]] != nil, err)
	}
}
