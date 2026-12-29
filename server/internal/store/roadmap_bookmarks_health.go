package store

import (
	"context"
	"sort"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/frankji-groundcontrol/insideout/server/internal/roadmaptime"
)

// hydrateBookmarkHealthTx fills Late (overdue unfinished leaves using the
// title-free cycle-safe structural reader), WaitsOn / Blocking (visibility-gated
// cross-boundary dependencies), and UnreadCount (each open unread
// followed_update counted once against its triggering viaNodeId), then sorts
// bookmarks by urgency first.
func hydrateBookmarkHealthTx(ctx context.Context, tx pgx.Tx, actorID uuid.UUID, items []RoadmapBookmark, now time.Time) error {
	if len(items) == 0 {
		return nil
	}
	ids := make([]uuid.UUID, len(items))
	byRoot := make(map[uuid.UUID]*RoadmapBookmark, len(items))
	for i := range items {
		ids[i] = items[i].Node.ID
		byRoot[items[i].Node.ID] = &items[i]
		items[i].WaitsOn = []RoadmapLink{}
		items[i].Blocking = []RoadmapLink{}
	}
	if err := bookmarkLateTx(ctx, tx, ids, byRoot, now); err != nil {
		return err
	}
	if err := bookmarkLinksTx(ctx, tx, ids, byRoot); err != nil {
		return err
	}
	if err := bookmarkUnreadTx(ctx, tx, actorID, ids, byRoot); err != nil {
		return err
	}
	sortBookmarksByUrgency(items)
	return nil
}

func bookmarkLateTx(ctx context.Context, tx pgx.Tx, ids []uuid.UUID, byRoot map[uuid.UUID]*RoadmapBookmark, now time.Time) error {
	rows, err := tx.Query(ctx, `SELECT root, status, deadline, is_leaf, zone FROM insideout._bookmark_subtree_stats($1)`, ids)
	if err != nil {
		return err
	}
	defer rows.Close()
	for rows.Next() {
		var root uuid.UUID
		var status, zone string
		var deadline *time.Time
		var isLeaf bool
		if err := rows.Scan(&root, &status, &deadline, &isLeaf, &zone); err != nil {
			return err
		}
		if !isLeaf || status == "done" || status == "validated" || deadline == nil {
			continue
		}
		here := now.In(roadmaptime.Zone(zone))
		if roadmaptime.DaysLeft(*deadline, here) < 0 {
			byRoot[root].Late++
		}
	}
	return rows.Err()
}

func bookmarkLinksTx(ctx context.Context, tx pgx.Tx, ids []uuid.UUID, byRoot map[uuid.UUID]*RoadmapBookmark) error {
	// Structural cycle-safe membership prevents restricted siblings from looking
	// external or losing re-shared grandchildren behind hidden parents, while
	// _waits_on / _waited_by still gate metadata and redact titles.
	rows, err := tx.Query(ctx, `WITH uniq AS (
		SELECT root, id FROM insideout._bookmark_structural_nodes($1)
	), links AS (
		SELECT u.root, true AS waits, w.id, w.title, w.status, w.owner_name, w.restricted, w.deadline, w.node_id AS inner_id
		FROM insideout._waits_on(ARRAY(SELECT DISTINCT id FROM uniq)) w JOIN uniq u ON u.id = w.node_id
		UNION ALL
		SELECT u.root, false, w.id, w.title, w.status, w.owner_name, w.restricted, w.deadline, w.node_id
		FROM insideout._waited_by(ARRAY(SELECT DISTINCT id FROM uniq)) w JOIN uniq u ON u.id = w.node_id
	)
	SELECT DISTINCT l.root, l.waits, l.id, l.title, l.status, l.owner_name, l.restricted, l.deadline
	FROM links l JOIN insideout.roadmap_nodes i ON i.id = l.inner_id
	WHERE l.status `+unfinished+` AND i.status `+unfinished+`
	  AND NOT EXISTS (SELECT 1 FROM uniq s2 WHERE s2.root = l.root AND s2.id = l.id)
	ORDER BY l.root, l.waits, l.title, l.id`, ids)
	if err != nil {
		return err
	}
	defer rows.Close()
	for rows.Next() {
		var root uuid.UUID
		var waits bool
		var l RoadmapLink
		if err := rows.Scan(&root, &waits, &l.ID, &l.Title, &l.Status, &l.OwnerName, &l.Restricted, &l.Deadline); err != nil {
			return err
		}
		if waits {
			byRoot[root].WaitsOn = append(byRoot[root].WaitsOn, l)
		} else {
			byRoot[root].Blocking = append(byRoot[root].Blocking, l)
		}
	}
	return rows.Err()
}

func bookmarkUnreadTx(ctx context.Context, tx pgx.Tx, actorID uuid.UUID, ids []uuid.UUID, byRoot map[uuid.UUID]*RoadmapBookmark) error {
	// Count each unread followed_update once against its triggering bookmark
	// only when the subscription still exists, matches notify_mode and current
	// ancestry, and predates the notice (never counting moved/recreated rows).
	rows, err := tx.Query(ctx, `
		WITH uniq AS (
			SELECT root, id FROM insideout._bookmark_structural_nodes($2)
		)
		SELECT b.node_id AS via_id, count(*)::int
		FROM insideout.notices m
		JOIN insideout.roadmap_nodes n ON n.id = m.node_id
		JOIN insideout.users s ON s.id = m.sender_id
		JOIN insideout.roadmap_bookmarks b
		  ON b.user_id = $1
		 AND b.node_id = (m.event_detail->>'viaNodeId')::uuid
		 AND b.node_id = ANY($2)
		 AND b.notify_mode <> 'none'
		 AND (b.notify_mode = 'subtree' OR b.node_id = m.node_id)
		 AND (
		   (m.event_detail ? 'viaSubscriptionId' AND (m.event_detail->>'viaSubscriptionId') = b.subscription_id::text)
		   OR (NOT (m.event_detail ? 'viaSubscriptionId') AND b.created_at <= m.created_at)
		 )
		JOIN uniq u ON u.root = b.node_id AND u.id = m.node_id
		WHERE m.user_id = $1
		  AND m.kind = 'followed_update'
		  AND m.closed_at IS NULL
		  AND m.read_at IS NULL
		  AND m.event_detail->>'viaNodeId' IS NOT NULL
		GROUP BY b.node_id`, actorID, ids)
	if err != nil {
		return err
	}
	defer rows.Close()
	for rows.Next() {
		var via uuid.UUID
		var count int
		if err := rows.Scan(&via, &count); err != nil {
			return err
		}
		if b, ok := byRoot[via]; ok {
			b.UnreadCount = count
		}
	}
	return rows.Err()
}

func bookmarkRank(b RoadmapBookmark) int {
	switch {
	case b.Late > 0:
		return 0
	case len(b.Blocking) > 0 || len(b.WaitsOn) > 0:
		return 1
	case b.UnreadCount > 0:
		return 2
	default:
		return 3
	}
}

func sortBookmarksByUrgency(items []RoadmapBookmark) {
	sort.SliceStable(items, func(i, j int) bool {
		ri, rj := bookmarkRank(items[i]), bookmarkRank(items[j])
		if ri != rj {
			return ri < rj
		}
		if items[i].Late != items[j].Late {
			return items[i].Late > items[j].Late
		}
		if items[i].UnreadCount != items[j].UnreadCount {
			return items[i].UnreadCount > items[j].UnreadCount
		}
		if !items[i].CreatedAt.Equal(items[j].CreatedAt) {
			return items[i].CreatedAt.After(items[j].CreatedAt)
		}
		if items[i].Node.Title != items[j].Node.Title {
			return items[i].Node.Title < items[j].Node.Title
		}
		return items[i].Node.ID.String() < items[j].Node.ID.String()
	})
}
