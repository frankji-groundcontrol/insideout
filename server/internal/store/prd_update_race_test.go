package store

import (
	"context"
	"errors"
	"testing"
	"time"
)

// A person saves while the coach's write is between its read and its update.
// The write rebuilds every section from that read, so it must notice.
func TestUpdateSections_ASaveInBetweenIsNotOverwritten(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	author, prd := mkRevisionPrd(t, st)

	person, err := st.Pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer person.Rollback(ctx) //nolint:errcheck // ends the test's own transaction
	if _, err := person.Exec(ctx, `SELECT set_config('app.user_id', $1, true)`, author.ID.String()); err != nil {
		t.Fatal(err)
	}
	if _, err := person.Exec(ctx, `UPDATE insideout.prds SET sections = jsonb_build_object('goals', 'theirs') WHERE id = $1`, prd.ID); err != nil {
		t.Fatal(err)
	}

	coach := make(chan error, 1)
	go func() {
		_, err := st.UpdateSections(ctx, author.ID, prd.ID, nil, map[string]string{"users": "coach"}, &prd.UpdatedAt)
		coach <- err
	}()
	select { // it has read the old row and now waits for the person's
	case err := <-coach:
		t.Fatalf("the coach's write did not wait: %v", err)
	case <-time.After(700 * time.Millisecond):
	}
	if err := person.Commit(ctx); err != nil {
		t.Fatal(err)
	}
	if err := <-coach; !errors.Is(err, ErrConflict) {
		t.Fatalf("coach's write over a newer save: %v, want ErrConflict", err)
	}
	got, err := st.GetPrdForMember(ctx, prd.ID, author.ID)
	if err != nil || got.Sections["goals"] != "theirs" {
		t.Fatalf("after both: %v %v, want the person's goals", got, err)
	}
}

// The other way round: the person's save carries no version, so it always
// wins, but only for the sections it names.
func TestUpdateSections_APersonsSaveKeepsWhatTheCoachWroteMeanwhile(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	author, prd := mkRevisionPrd(t, st)

	coach, err := st.Pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer coach.Rollback(ctx) //nolint:errcheck // ends the test's own transaction
	if _, err := coach.Exec(ctx, `SELECT set_config('app.user_id', $1, true)`, author.ID.String()); err != nil {
		t.Fatal(err)
	}
	if _, err := coach.Exec(ctx, `UPDATE insideout.prds SET sections = sections || '{"goals":"coach"}' WHERE id = $1`, prd.ID); err != nil {
		t.Fatal(err)
	}

	person := make(chan error, 1)
	go func() {
		_, err := st.UpdateSections(ctx, author.ID, prd.ID, nil, map[string]string{"users": "mine"}, nil)
		person <- err
	}()
	select { // it has read the old row and now waits for the coach's
	case err := <-person:
		t.Fatalf("the person's save did not wait: %v", err)
	case <-time.After(700 * time.Millisecond):
	}
	if err := coach.Commit(ctx); err != nil {
		t.Fatal(err)
	}
	if err := <-person; err != nil {
		t.Fatal(err)
	}
	got, err := st.GetPrdForMember(ctx, prd.ID, author.ID)
	if err != nil || got.Sections["goals"] != "coach" || got.Sections["users"] != "mine" {
		t.Fatalf("after both: %v %v, want the coach's goals and the person's users", got, err)
	}
}

// The author takes a PRD back while an admin is approving it: the approval must
// not land on a PRD that is a draft again.
func TestUpdatePrdStatus_AnApprovalOfAPrdJustTakenBackIsRefused(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	author, prd := mkRevisionPrd(t, st)
	if _, err := st.UpdatePrdStatus(ctx, author.ID, prd.ID, "reviewing", nil); err != nil {
		t.Fatal(err)
	}

	back, err := st.Pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer back.Rollback(ctx) //nolint:errcheck // ends the test's own transaction
	if _, err := back.Exec(ctx, `SELECT set_config('app.user_id', $1, true)`, author.ID.String()); err != nil {
		t.Fatal(err)
	}
	if _, err := back.Exec(ctx, `UPDATE insideout.prds SET status = 'draft' WHERE id = $1`, prd.ID); err != nil {
		t.Fatal(err)
	}

	approval := make(chan error, 1)
	go func() {
		_, err := st.UpdatePrdStatus(ctx, author.ID, prd.ID, "approved", nil)
		approval <- err
	}()
	select { // it has read "reviewing" and now waits for the author's move
	case err := <-approval:
		t.Fatalf("the approval did not wait: %v", err)
	case <-time.After(700 * time.Millisecond):
	}
	if err := back.Commit(ctx); err != nil {
		t.Fatal(err)
	}
	if err := <-approval; !errors.Is(err, ErrConflict) {
		t.Fatalf("approval of a draft: %v, want ErrConflict", err)
	}
}
