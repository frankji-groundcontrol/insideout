package store

import (
	"context"
	"errors"
	"testing"

	"github.com/jackc/pgx/v5"
)

// Text saved after the caller looked is not replaced unseen, and a revision
// from before titles were kept leaves the title alone.
func TestRestoreRevision_NewerTextAndOldRevisions(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	author, prd := mkRevisionPrd(t, st)
	rev, err := st.CreateRevision(ctx, author.ID, prd.ID, nil)
	if err != nil {
		t.Fatal(err)
	}
	title := "Renamed"
	saved, err := st.UpdateSections(ctx, author.ID, prd.ID, &title, map[string]string{"goals": "newer"}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.RestoreRevision(ctx, author.ID, prd.ID, rev.Revision, prd.UpdatedAt); !errors.Is(err, ErrConflict) {
		t.Fatalf("restore over newer text: %v, want ErrConflict", err)
	}
	if revs, err := st.ListRevisions(ctx, author.ID, prd.ID); err != nil || len(revs) != 1 {
		t.Fatalf("%d revisions (%v) after the refused restore, want 1", len(revs), err)
	}

	if err := st.withUserContext(ctx, author.ID, func(tx pgx.Tx) error {
		_, err := tx.Exec(ctx, `INSERT INTO insideout.prd_revisions (prd_id, revision, sections, created_by)
			VALUES ($1, 0, '{"goals":"untitled"}'::jsonb, $2)`, prd.ID, author.ID)
		return err
	}); err != nil {
		t.Fatal(err)
	}
	got, err := st.RestoreRevision(ctx, author.ID, prd.ID, 0, saved.UpdatedAt)
	if err != nil || got.Title != title || got.Sections["goals"] != "untitled" {
		t.Fatalf("restored = %+v (%v), want the old goals under the title it has", got, err)
	}
}
