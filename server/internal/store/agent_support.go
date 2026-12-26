package store

import (
	"context"
	"errors"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// PrdByProject returns the PRD a project works from, for agent context
// assembly: the newest of its PRDs (PrdIDForProject's rule), nil with none.
// RLS applies with actorID.
func (s *Store) PrdByProject(ctx context.Context, actorID, projectID uuid.UUID) (*Prd, error) {
	var p *Prd
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) (err error) {
		p, err = scanPrd(tx.QueryRow(ctx, `
			SELECT `+prdColumns+` FROM insideout.prds
			WHERE project_id = $1 ORDER BY created_at DESC LIMIT 1`, projectID))
		return err
	})
	if errors.Is(err, ErrNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return p, nil
}

// EvidenceCountsByProject counts evidence rows per roadmap node of a
// project, for the compact agent context.
func (s *Store) EvidenceCountsByProject(ctx context.Context, actorID, projectID uuid.UUID) (map[string]int, error) {
	out := map[string]int{}
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		rows, err := tx.Query(ctx, `
			SELECT e.node_id::text, count(*)
			FROM insideout.roadmap_evidence e
			JOIN insideout.roadmap_nodes n ON n.id = e.node_id
			WHERE n.project_id = $1
			GROUP BY e.node_id`, projectID)
		if err != nil {
			return err
		}
		defer rows.Close()
		for rows.Next() {
			var id string
			var n int
			if err := rows.Scan(&id, &n); err != nil {
				return err
			}
			out[id] = n
		}
		return rows.Err()
	})
	return out, err
}
