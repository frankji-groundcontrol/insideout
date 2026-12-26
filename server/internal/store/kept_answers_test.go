package store

import (
	"context"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// ageAnswer makes a claim look as if it was made ago.
func ageAnswer(t *testing.T, st *Store, user uuid.UUID, key string, ago time.Duration) {
	t.Helper()
	err := st.withUserContext(context.Background(), user, func(tx pgx.Tx) error {
		_, err := tx.Exec(context.Background(), `UPDATE insideout.kept_answers SET created_at = now() - make_interval(secs => $2) WHERE key = $1`, key, ago.Seconds())
		return err
	})
	if err != nil {
		t.Fatalf("age %s: %v", key, err)
	}
}

func TestClaimKey_AfterACrashAndAfterADay(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	u := mkUser(t, st)
	claim := func(key, hash string) *KeptAnswer {
		t.Helper()
		kept, err := st.ClaimKey(ctx, u.ID, key, hash)
		if err != nil {
			t.Fatalf("claim %s: %v", key, err)
		}
		return kept
	}

	// The process died before it stored an answer.
	claim("crash", "a")
	if kept := claim("crash", "a"); kept == nil || kept.Status != 0 {
		t.Fatalf("a running claim answered %+v", kept)
	}
	ageAnswer(t, st, u.ID, "crash", 2*abandonedClaim)
	if kept := claim("crash", "b"); kept == nil || kept.RequestHash != "a" {
		t.Errorf("another body took over an abandoned key: %+v", kept)
	}
	if kept := claim("crash", "a"); kept != nil {
		t.Errorf("an abandoned key was not taken over: %+v", kept)
	}

	// An answer lasts a day, and the reaper deletes it then.
	body := "{}"
	for _, key := range []string{"day", "old", "new"} {
		claim(key, "a")
		if err := st.KeepAnswer(ctx, u.ID, key, 201, &body); err != nil {
			t.Fatal(err)
		}
	}
	ageAnswer(t, st, u.ID, "day", keptAnswerRetention+time.Minute)
	if kept := claim("day", "a"); kept != nil {
		t.Errorf("an answer of yesterday still stands: %+v", kept)
	}
	ageAnswer(t, st, u.ID, "old", keptAnswerRetention+time.Minute)
	if _, err := st.ReapStaleAIRuns(ctx, 10*time.Minute); err != nil {
		t.Fatal(err)
	}
	const exists = `SELECT EXISTS (SELECT 1 FROM insideout.kept_answers WHERE user_id = $1 AND key = $2)`
	if existsRow(t, st, exists, u.ID, "old") {
		t.Error("the reaper left an answer older than a day")
	}
	if !existsRow(t, st, exists, u.ID, "new") {
		t.Error("the reaper took a new answer")
	}
}
