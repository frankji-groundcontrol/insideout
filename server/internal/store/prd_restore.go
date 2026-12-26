package store

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"maps"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// RestoreRevision makes the title and sections of a revision the PRD's text
// again, through the same write as any edit, and records that as a new
// revision. Text that is in no revision yet is recorded first, so nothing is
// lost. It takes Edit. Restoring what the PRD already says writes nothing.
//
// readAt is the UpdatedAt of the PRD the caller checked: a PRD saved since
// answers ErrConflict.
func (s *Store) RestoreRevision(ctx context.Context, actorID, prdID uuid.UUID, revision int, readAt time.Time) (*Prd, error) {
	var restored *Prd
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := lockPrdRevisions(ctx, tx, prdID); err != nil {
			return err
		}
		prd, err := requirePrdEditor(ctx, tx, prdID, actorID)
		if err != nil {
			return err
		}
		var title *string // nil in a revision from before titles were kept
		var sections map[string]string
		err = tx.QueryRow(ctx, `
			SELECT title, sections FROM insideout.prd_revisions
			WHERE prd_id = $1 AND revision = $2`, prdID, revision).Scan(&title, &sections)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return err
		}
		now, then := emptySections(), emptySections()
		maps.Copy(now, prd.Sections)
		maps.Copy(then, sections)
		if (title == nil || *title == prd.Title) && maps.Equal(now, then) {
			restored = prd
			return nil
		}
		if restored, err = updateSections(ctx, tx, actorID, prdID, title, then, &readAt); err != nil {
			return err
		}
		return recordRestore(ctx, tx, actorID, prd, restored, revision)
	})
	if err != nil {
		return nil, err
	}
	return restored, nil
}

// recordRestore writes the revision of the restored text and, before it, one
// of the text it replaced unless a revision holds that already.
func recordRestore(ctx context.Context, tx pgx.Tx, actorID uuid.UUID, before, restored *Prd, revision int) error {
	add := func(prd *Prd, note string) error {
		sections, err := json.Marshal(prd.Sections)
		if err != nil {
			return err
		}
		restored.CurrentRevision++
		_, err = tx.Exec(ctx, `
			INSERT INTO insideout.prd_revisions (prd_id, revision, title, sections, created_by, note, restore_of)
			VALUES ($1, $2, $3, $4::jsonb, $5, $6, $7)`,
			prd.ID, restored.CurrentRevision, prd.Title, string(sections), actorID, note, revision)
		return err
	}
	sections, err := json.Marshal(before.Sections)
	if err != nil {
		return err
	}
	var kept bool
	if err := tx.QueryRow(ctx, `
		SELECT EXISTS (SELECT 1 FROM insideout.prd_revisions
			WHERE prd_id = $1 AND title = $2 AND sections = $3::jsonb)`,
		before.ID, before.Title, string(sections)).Scan(&kept); err != nil {
		return err
	}
	if !kept {
		if err := add(before, fmt.Sprintf("Before restoring revision %d", revision)); err != nil {
			return err
		}
	}
	if err := add(restored, fmt.Sprintf("Restored revision %d", revision)); err != nil {
		return err
	}
	return tx.QueryRow(ctx, `UPDATE insideout.prds SET current_revision = $2 WHERE id = $1 RETURNING updated_at`,
		restored.ID, restored.CurrentRevision).Scan(&restored.UpdatedAt)
}
