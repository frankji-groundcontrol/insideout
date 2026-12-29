package store

import (
	"context"
	"encoding/json"
	"maps"
	"slices"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// FollowedFieldDiff is one scalar before/after change stored inside
// notices.event_detail. Owner ids are resolved to live display names at read
// time; erased accounts leave empty strings (no PII persisted in notices).
type FollowedFieldDiff struct {
	From *string `json:"from,omitempty"`
	To   *string `json:"to,omitempty"`
}

// FollowedDetail is the read-time view of notices.event_detail for a
// followed_update notice. Stale, moved, or unsubscribed parent/via references
// are stripped at read time.
type FollowedDetail struct {
	Op          string                       `json:"op"`
	CreatorName string                       `json:"creatorName,omitempty"`
	ParentID    *string                      `json:"parentId,omitempty"`
	ParentTitle string                       `json:"parentTitle,omitempty"`
	ViaNodeID   *string                      `json:"viaNodeId,omitempty"`
	ViaTitle    string                       `json:"viaTitle,omitempty"`
	Changes     map[string]FollowedFieldDiff `json:"changes,omitempty"`
}

type rawFollowedDetail struct {
	Op        string                       `json:"op"`
	CreatorID *string                      `json:"creatorId"`
	ParentID  *string                      `json:"parentId"`
	ViaNodeID *string                      `json:"viaNodeId"`
	Changes   map[string]FollowedFieldDiff `json:"changes"`
}

// resolveNoticeDetailsTx parses raw event_detail JSON blobs and resolves
// live node titles (under current RLS), active bookmark ancestry/mode/age
// validation, and user names (empty when erased).
func resolveNoticeDetailsTx(ctx context.Context, tx pgx.Tx, notices []Notice) error {
	raws, nodeIDs, viaCandidates, userIDs := collectNoticeRefs(notices)
	if len(raws) == 0 {
		return nil
	}
	titles, err := visibleNodeTitlesTx(ctx, tx, nodeIDs)
	if err != nil {
		return err
	}
	names, err := liveUsernamesTx(ctx, tx, userIDs)
	if err != nil {
		return err
	}
	validVia, err := validBookmarkLinksTx(ctx, tx, viaCandidates, notices, raws)
	if err != nil {
		return err
	}
	for i, raw := range raws {
		if raw != nil {
			notices[i].EventDetail = buildFollowedDetail(notices[i].ID, raw, titles, names, validVia)
		}
	}
	return nil
}

func collectNoticeRefs(notices []Notice) (raws []*rawFollowedDetail, nodeIDs, viaIDs, userIDs []uuid.UUID) {
	nodes := map[uuid.UUID]struct{}{}
	vias := map[uuid.UUID]struct{}{}
	users := map[uuid.UUID]struct{}{}
	any := false
	raws = make([]*rawFollowedDetail, len(notices))
	for i := range notices {
		n := &notices[i]
		if n.Kind != "followed_update" || len(n.rawDetail) == 0 {
			continue
		}
		var raw rawFollowedDetail
		if err := json.Unmarshal(n.rawDetail, &raw); err != nil {
			continue
		}
		any = true
		raws[i] = &raw
		if id := parseUUIDPtr(raw.ParentID); id != nil {
			nodes[*id] = struct{}{}
		}
		if id := parseUUIDPtr(raw.ViaNodeID); id != nil {
			nodes[*id] = struct{}{}
			vias[*id] = struct{}{}
		}
		if id := parseUUIDPtr(raw.CreatorID); id != nil {
			users[*id] = struct{}{}
		}
		if diff, ok := raw.Changes["owner"]; ok {
			if id := parseUUIDPtr(diff.From); id != nil {
				users[*id] = struct{}{}
			}
			if id := parseUUIDPtr(diff.To); id != nil {
				users[*id] = struct{}{}
			}
		}
	}
	if !any {
		return nil, nil, nil, nil
	}
	return raws, slices.Collect(maps.Keys(nodes)), slices.Collect(maps.Keys(vias)), slices.Collect(maps.Keys(users))
}

func buildFollowedDetail(noticeID uuid.UUID, raw *rawFollowedDetail, titles map[uuid.UUID]string, names map[uuid.UUID]string, validVia map[uuid.UUID]bool) *FollowedDetail {
	d := &FollowedDetail{Op: raw.Op}
	if id := parseUUIDPtr(raw.CreatorID); id != nil {
		d.CreatorName = names[*id]
	}
	if id := parseUUIDPtr(raw.ParentID); id != nil {
		if title, ok := titles[*id]; ok {
			s := id.String()
			d.ParentID, d.ParentTitle = &s, title
		}
	}
	if id := parseUUIDPtr(raw.ViaNodeID); id != nil {
		if title, ok := titles[*id]; ok && validVia[noticeID] {
			s := id.String()
			d.ViaNodeID, d.ViaTitle = &s, title
		}
	}
	if len(raw.Changes) > 0 {
		d.Changes = make(map[string]FollowedFieldDiff, len(raw.Changes))
		for k, v := range raw.Changes {
			if k == "owner" {
				v = FollowedFieldDiff{
					From: resolveOwnerName(v.From, names),
					To:   resolveOwnerName(v.To, names),
				}
			}
			d.Changes[k] = v
		}
	}
	return d
}

// validBookmarkLinksTx returns notice IDs whose viaNodeId still matches an
// active bookmark with compatible notify_mode, current ancestry, and
// created_at <= notice.created_at (so moved/recreated rows never mute the
// wrong subscription).
func validBookmarkLinksTx(ctx context.Context, tx pgx.Tx, viaIDs []uuid.UUID, notices []Notice, raws []*rawFollowedDetail) (map[uuid.UUID]bool, error) {
	out := map[uuid.UUID]bool{}
	if len(viaIDs) == 0 {
		return out, nil
	}
	var noticeIDs []uuid.UUID
	var nodeIDs []uuid.UUID
	var vias []uuid.UUID
	for i, raw := range raws {
		if raw == nil {
			continue
		}
		via := parseUUIDPtr(raw.ViaNodeID)
		if via == nil {
			continue
		}
		noticeIDs = append(noticeIDs, notices[i].ID)
		nodeIDs = append(nodeIDs, notices[i].PageID)
		vias = append(vias, *via)
	}
	if len(noticeIDs) == 0 {
		return out, nil
	}
	rows, err := tx.Query(ctx, `
		WITH pairs AS (
			SELECT * FROM unnest($1::uuid[], $2::uuid[], $3::uuid[]) AS t(notice_id, node_id, via_id)
		), uniq AS (
			SELECT root, id FROM insideout._bookmark_structural_nodes($4)
		)
		SELECT p.notice_id
		FROM pairs p
		JOIN insideout.notices m ON m.id = p.notice_id
		JOIN insideout.roadmap_bookmarks b
		  ON b.user_id = m.user_id
		 AND b.node_id = p.via_id
		 AND b.notify_mode <> 'none'
		 AND (b.notify_mode = 'subtree' OR b.node_id = p.node_id)
		 AND (
		   (m.event_detail ? 'viaSubscriptionId' AND (m.event_detail->>'viaSubscriptionId') = b.subscription_id::text)
		   OR (NOT (m.event_detail ? 'viaSubscriptionId') AND b.created_at <= m.created_at)
		 )
		JOIN uniq u ON u.root = p.via_id AND u.id = p.node_id`, noticeIDs, nodeIDs, vias, viaIDs)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var id uuid.UUID
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		out[id] = true
	}
	return out, rows.Err()
}

func parseUUIDPtr(raw *string) *uuid.UUID {
	if raw == nil || *raw == "" || *raw == "null" {
		return nil
	}
	id, err := uuid.Parse(*raw)
	if err != nil {
		return nil
	}
	return &id
}

func resolveOwnerName(raw *string, names map[uuid.UUID]string) *string {
	id := parseUUIDPtr(raw)
	if id == nil {
		return nil
	}
	name := names[*id] // "" when erased or missing
	return &name
}

func visibleNodeTitlesTx(ctx context.Context, tx pgx.Tx, ids []uuid.UUID) (map[uuid.UUID]string, error) {
	out := make(map[uuid.UUID]string, len(ids))
	if len(ids) == 0 {
		return out, nil
	}
	rows, err := tx.Query(ctx, `SELECT id, title FROM insideout.roadmap_nodes WHERE id = ANY($1)`, ids)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var id uuid.UUID
		var title string
		if err := rows.Scan(&id, &title); err != nil {
			return nil, err
		}
		out[id] = title
	}
	return out, rows.Err()
}

func liveUsernamesTx(ctx context.Context, tx pgx.Tx, ids []uuid.UUID) (map[uuid.UUID]string, error) {
	out := make(map[uuid.UUID]string, len(ids))
	if len(ids) == 0 {
		return out, nil
	}
	rows, err := tx.Query(ctx, `SELECT id, username FROM insideout.users WHERE id = ANY($1)`, ids)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var id uuid.UUID
		var name string
		if err := rows.Scan(&id, &name); err != nil {
			return nil, err
		}
		out[id] = name
	}
	return out, rows.Err()
}
