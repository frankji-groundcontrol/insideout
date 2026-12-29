package store

import (
	"context"
	"errors"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

// RoadmapBookmark is one personal shortcut to a roadmap node, carrying its
// current view, project name, path, and when it was bookmarked.
type RoadmapBookmark struct {
	Node        RoadmapNode
	WorkspaceID uuid.UUID
	ProjectName string
	Ancestors   []RoadmapNodeRef
	CreatedAt   time.Time
}

// ListBookmarks returns the actor's bookmarked nodes that they can still view,
// newest bookmark first. Nodes removed or revoked concurrently are skipped.
func (s *Store) ListBookmarks(ctx context.Context, actorID uuid.UUID) ([]RoadmapBookmark, error) {
	out := []RoadmapBookmark{}
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		rows, err := tx.Query(ctx, `
			SELECT b.node_id, p.title, p.workspace_id, b.created_at
			FROM insideout.roadmap_bookmarks b
			JOIN insideout.roadmap_nodes n ON n.id = b.node_id
			JOIN insideout.projects p ON p.id = n.project_id
			WHERE b.user_id = $1
			ORDER BY b.created_at DESC, n.title, b.node_id`, actorID)
		if err != nil {
			return err
		}
		var ids []uuid.UUID
		var items []RoadmapBookmark
		for rows.Next() {
			var id uuid.UUID
			var item RoadmapBookmark
			if err := rows.Scan(&id, &item.ProjectName, &item.WorkspaceID, &item.CreatedAt); err != nil {
				rows.Close()
				return err
			}
			ids, items = append(ids, id), append(items, item)
		}
		rows.Close()
		if err := rows.Err(); err != nil {
			return err
		}
		out, err = hydrateBookmarksTx(ctx, tx, actorID, ids, items)
		return err
	})
	return out, err
}

func hydrateBookmarksTx(ctx context.Context, tx pgx.Tx, actorID uuid.UUID, ids []uuid.UUID, items []RoadmapBookmark) ([]RoadmapBookmark, error) {
	if len(ids) == 0 {
		return []RoadmapBookmark{}, nil
	}
	nRows, err := tx.Query(ctx, nodeViewSelect()+` WHERE n.id = ANY($2)`, actorID, ids)
	if err != nil {
		return nil, err
	}
	byID := make(map[uuid.UUID]RoadmapNode, len(ids))
	for nRows.Next() {
		n, err := scanNodeView(nRows)
		if err != nil {
			nRows.Close()
			return nil, err
		}
		byID[n.ID] = n
	}
	nRows.Close()
	if err := nRows.Err(); err != nil {
		return nil, err
	}
	kept := make([]RoadmapBookmark, 0, len(byID))
	keptIDs := make([]uuid.UUID, 0, len(byID))
	keptNodes := make([]RoadmapNode, 0, len(byID))
	for i, id := range ids {
		if n, ok := byID[id]; ok {
			kept, keptIDs, keptNodes = append(kept, items[i]), append(keptIDs, id), append(keptNodes, n)
		}
	}
	if len(keptNodes) == 0 {
		return []RoadmapBookmark{}, nil
	}
	if err := attachBelowTx(ctx, tx, actorID, keptNodes); err != nil {
		return nil, err
	}
	paths, err := ancestorsTx(ctx, tx, keptIDs)
	if err != nil {
		return nil, err
	}
	for i, n := range keptNodes {
		kept[i].Node, kept[i].Ancestors = n, paths[n.ID]
	}
	return kept, nil
}

// lockUserBookmarksTx serializes bookmark writes against account erasure and
// workspace removal for the same user so an uncommitted PUT cannot survive
// cleanup.
func lockUserBookmarksTx(ctx context.Context, tx pgx.Tx, userID uuid.UUID) error {
	_, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtextextended('bookmarks ' || $1, 0))`, userID.String())
	return err
}

// AddBookmark saves nodeID as a personal bookmark for actorID. Returns
// ErrNotFound when the node does not exist or is not visible to actorID
// (including concurrent deletion or revocation).
func (s *Store) AddBookmark(ctx context.Context, actorID, nodeID uuid.UUID) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := lockUserBookmarksTx(ctx, tx, actorID); err != nil {
			return err
		}
		if err := requirePage(ctx, tx, PageTask, nodeID, actorID, AccessView); err != nil {
			return err
		}
		tag, err := tx.Exec(ctx, `
			INSERT INTO insideout.roadmap_bookmarks (user_id, node_id)
			SELECT $1, n.id FROM insideout.roadmap_nodes n
			WHERE n.id = $2 AND insideout._page_level('task', n.id, $1) >= 1
			ON CONFLICT (user_id, node_id) DO NOTHING`, actorID, nodeID)
		if err != nil {
			var pgErr *pgconn.PgError
			if errors.As(err, &pgErr) && (pgErr.Code == "23503" || pgErr.Code == "42501") {
				return ErrNotFound
			}
			return err
		}
		if tag.RowsAffected() == 0 {
			// Check node visibility (not bookmark existence) so a duplicate PUT
			// racing a DELETE stays idempotent instead of returning 404.
			var visible bool
			if err := tx.QueryRow(ctx, `SELECT insideout._page_level('task', $2, $1) >= 1`, actorID, nodeID).Scan(&visible); err != nil {
				return err
			}
			if !visible {
				return ErrNotFound
			}
		}
		return nil
	})
}

// RemoveBookmark removes nodeID from actorID's bookmarks even if access to the
// node has since been revoked. Idempotent.
func (s *Store) RemoveBookmark(ctx context.Context, actorID, nodeID uuid.UUID) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := lockUserBookmarksTx(ctx, tx, actorID); err != nil {
			return err
		}
		_, err := tx.Exec(ctx, `SELECT insideout._remove_bookmark($1)`, nodeID)
		return err
	})
}
