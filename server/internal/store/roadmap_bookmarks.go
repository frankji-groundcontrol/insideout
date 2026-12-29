package store

import (
	"context"
	"errors"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

// ErrInvalidNotifyMode rejects values outside none | node | subtree.
var ErrInvalidNotifyMode = errors.New("invalid notifyMode: want none, node, or subtree")

// ValidNotifyMode reports whether mode is one of the allowed bookmark alert modes.
func ValidNotifyMode(mode string) bool {
	return mode == "none" || mode == "node" || mode == "subtree"
}

// RoadmapBookmark is one personal shortcut to a roadmap node, carrying its
// current view, project name, path, alert mode, subtree health, and timestamp.
type RoadmapBookmark struct {
	Node        RoadmapNode
	WorkspaceID uuid.UUID
	ProjectName string
	Ancestors   []RoadmapNodeRef
	NotifyMode  string
	Late        int
	WaitsOn     []RoadmapLink
	Blocking    []RoadmapLink
	UnreadCount int
	CreatedAt   time.Time
}

// ListBookmarks returns the actor's bookmarked nodes that they can still view,
// hydrated with live health and sorted by urgency first. Nodes removed or
// revoked concurrently are skipped.
func (s *Store) ListBookmarks(ctx context.Context, actorID uuid.UUID) ([]RoadmapBookmark, error) {
	out := []RoadmapBookmark{}
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		rows, err := tx.Query(ctx, `
			SELECT b.node_id, p.title, p.workspace_id, b.notify_mode, b.created_at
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
			if err := rows.Scan(&id, &item.ProjectName, &item.WorkspaceID, &item.NotifyMode, &item.CreatedAt); err != nil {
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
	if err := hydrateBookmarkHealthTx(ctx, tx, actorID, kept, time.Now()); err != nil {
		return nil, err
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

// AddBookmark saves nodeID as a personal bookmark for actorID. A bare call
// (no notifyMode) defaults to "subtree" on insert and preserves the existing
// mode on conflict; an explicit mode sets or updates notify_mode.
func (s *Store) AddBookmark(ctx context.Context, actorID, nodeID uuid.UUID, notifyMode ...string) error {
	explicit := len(notifyMode) > 0 && notifyMode[0] != ""
	mode := "subtree"
	if explicit {
		if !ValidNotifyMode(notifyMode[0]) {
			return ErrInvalidNotifyMode
		}
		mode = notifyMode[0]
	}
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := lockUserBookmarksTx(ctx, tx, actorID); err != nil {
			return err
		}
		if err := requirePage(ctx, tx, PageTask, nodeID, actorID, AccessView); err != nil {
			return err
		}
		conflict := `DO NOTHING`
		if explicit {
			conflict = `DO UPDATE SET notify_mode = EXCLUDED.notify_mode`
		}
		tag, err := tx.Exec(ctx, `
			INSERT INTO insideout.roadmap_bookmarks (user_id, node_id, notify_mode)
			SELECT $1, n.id, $3 FROM insideout.roadmap_nodes n
			WHERE n.id = $2 AND insideout._page_level('task', n.id, $1) >= 1
			ON CONFLICT (user_id, node_id) `+conflict, actorID, nodeID, mode)
		if err != nil {
			var pgErr *pgconn.PgError
			if errors.As(err, &pgErr) && (pgErr.Code == "23503" || pgErr.Code == "42501") {
				return ErrNotFound
			}
			return err
		}
		if tag.RowsAffected() == 0 {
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

// BookmarkMuteGuard pins an alert-originated bookmark mute to the exact
// followed_update notice/revision and subscription ancestry the user saw.
type BookmarkMuteGuard struct {
	NoticeID uuid.UUID
	EventRev int
}

// SetBookmarkNotifyMode updates notify_mode ONLY on an existing visible
// bookmark (returns ErrNotFound when missing or revoked; never upserts). When
// guard is supplied (e.g. from Alerts "Stop alerts"), the update succeeds only
// if that open followed_update still matches event_rev, points to nodeID, and
// the locked bookmark predates the notice and still covers the changed node.
func (s *Store) SetBookmarkNotifyMode(ctx context.Context, actorID, nodeID uuid.UUID, mode string, guard ...BookmarkMuteGuard) error {
	if !ValidNotifyMode(mode) {
		return ErrInvalidNotifyMode
	}
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := lockUserBookmarksTx(ctx, tx, actorID); err != nil {
			return err
		}
		if len(guard) > 0 {
			g := guard[0]
			var valid bool
			err := tx.QueryRow(ctx, `
				SELECT EXISTS (
					SELECT 1 FROM insideout._bookmark_structural_nodes(ARRAY[$4]::uuid[]) u
					WHERE u.root = $4 AND u.id = m.node_id
				)
				FROM insideout.notices m
				JOIN insideout.roadmap_nodes n ON n.id = m.node_id
				JOIN insideout.users s ON s.id = m.sender_id
				JOIN insideout.roadmap_bookmarks b
				  ON b.user_id = $1
				 AND b.node_id = $4
				 AND (
				   (m.event_detail ? 'viaSubscriptionId' AND (m.event_detail->>'viaSubscriptionId') = b.subscription_id::text)
				   OR (NOT (m.event_detail ? 'viaSubscriptionId') AND b.created_at <= m.created_at)
				 )
				 AND b.notify_mode <> 'none'
				 AND (b.notify_mode = 'subtree' OR b.node_id = m.node_id)
				WHERE m.id = $2
				  AND m.user_id = $1
				  AND m.kind = 'followed_update'
				  AND m.closed_at IS NULL
				  AND m.event_rev = $3
				  AND (m.event_detail->>'viaNodeId') = $4::text
				FOR UPDATE OF m, b`, actorID, g.NoticeID, g.EventRev, nodeID).Scan(&valid)
			if err != nil {
				if errors.Is(err, pgx.ErrNoRows) {
					return ErrNoticeChanged
				}
				return err
			}
			if !valid {
				return ErrNoticeChanged
			}
		}
		tag, err := tx.Exec(ctx, `
			UPDATE insideout.roadmap_bookmarks
			SET notify_mode = $3
			WHERE user_id = $1 AND node_id = $2`, actorID, nodeID, mode)
		if err != nil {
			return err
		}
		if tag.RowsAffected() == 0 {
			return ErrNotFound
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
