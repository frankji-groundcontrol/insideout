package store

import (
	"context"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// SearchWorkspacePrds returns the workspace's PRDs other than exclude whose
// title or sections hold any of terms, ignoring case: the ones holding most
// terms first, then newest. No terms lists them all. A non-member gets
// ErrForbidden.
func (s *Store) SearchWorkspacePrds(ctx context.Context, actorID, workspaceID, exclude uuid.UUID, terms []string, limit int) ([]PrdSummary, error) {
	if terms == nil {
		terms = []string{} // a nil slice binds as NULL, which matches nothing
	}
	out := []PrdSummary{}
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if _, err := requireMember(ctx, tx, workspaceID, actorID); err != nil {
			return err
		}
		rows, err := tx.Query(ctx, `
			SELECT p.id, p.title, p.status, p.author_id, COALESCE(u.username, ''), p.project_id, p.updated_at
			FROM insideout.prds p
			LEFT JOIN insideout.users u ON u.id = p.author_id
			CROSS JOIN LATERAL (
				SELECT count(*) AS n FROM unnest($3::text[]) AS term
				WHERE strpos(lower(p.title || ' ' || COALESCE(
					(SELECT string_agg(value, ' ') FROM jsonb_each_text(p.sections)), '')), lower(term)) > 0
			) hits
			WHERE p.workspace_id = $1 AND p.id <> $2
			  AND (cardinality($3::text[]) = 0 OR hits.n > 0)
			ORDER BY hits.n DESC, p.updated_at DESC, p.id
			LIMIT $4`, workspaceID, exclude, terms, limit)
		if err != nil {
			return err
		}
		defer rows.Close()
		for rows.Next() {
			var p PrdSummary
			if err := rows.Scan(&p.ID, &p.Title, &p.Status, &p.AuthorID, &p.AuthorName, &p.ProjectID, &p.UpdatedAt); err != nil {
				return err
			}
			out = append(out, p)
		}
		return rows.Err()
	})
	if err != nil {
		return nil, err
	}
	return out, nil
}
