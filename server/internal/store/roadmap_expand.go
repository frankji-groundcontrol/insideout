package store

import (
	"context"
	"errors"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// expandFailAt, when > 0, makes ExpandRoadmapNode fail the Nth child insert
// (1-based). Test-only seam to exercise single-transaction rollback — the
// table has no title-length CHECK to trip, so this is the no-mocks failure
// route. Never set in prod.
var expandFailAt int

// ExpandRoadmapNode inserts all proposed children under parentID in one
// transaction — either the whole AI expansion lands or none of it does.
// Children append after any existing siblings. It takes a writer of the parent
// (requireWriterUnder: a delegate breaks down inside their subtree), and each
// child goes in through createRoadmapNodeTx, behind the same per-project lock
// as a manual add.
func (s *Store) ExpandRoadmapNode(ctx context.Context, actorID, parentID uuid.UUID, children []RoadmapPlanNode) ([]RoadmapNode, error) {
	var out []RoadmapNode
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		var projectID uuid.UUID
		err := tx.QueryRow(ctx, `SELECT project_id FROM insideout.roadmap_nodes WHERE id = $1`, parentID).Scan(&projectID)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return err
		}
		// Up front, so an expansion with nothing to add is refused too.
		if err := requireWriterUnder(ctx, tx, projectID, &parentID, actorID); err != nil {
			return err
		}
		var ids []uuid.UUID

		for i, c := range children {
			if expandFailAt > 0 && i+1 == expandFailAt {
				return errors.New("expand: injected failure")
			}
			n, err := createRoadmapNodeTx(ctx, tx, actorID, projectID, &parentID, c.Title, c.Description)
			if err != nil {
				return err
			}
			ids = append(ids, n.ID)
		}
		// The steps come from where their task does.
		if _, err := tx.Exec(ctx, `
			UPDATE insideout.roadmap_nodes c SET prd_id = p.prd_id, prd_section = p.prd_section, prd_revision = p.prd_revision
			FROM insideout.roadmap_nodes p WHERE p.id = $1 AND p.prd_id IS NOT NULL AND c.id = ANY($2)`, parentID, ids); err != nil {
			return err
		}
		out, err = readNodeViewsTx(ctx, tx, actorID, ids)
		return err
	})
	if err != nil {
		return nil, err
	}
	if len(out) > 0 {
		s.noteRoadmapChange(out[0].ProjectID)
	}
	return out, nil
}
