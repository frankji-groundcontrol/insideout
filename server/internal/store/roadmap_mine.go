package store

import (
	"context"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/frankji-groundcontrol/insideout/server/internal/roadmaptime"
)

// AssignedNodeRef is a node explicitly owned by the actor beneath an unowned
// root that only appeared in My Work via plan-writer fallback.
type AssignedNodeRef struct {
	ID       uuid.UUID
	Title    string
	Status   string
	Deadline *time.Time
}

// MyRoadmapRoot is one root of a person's work tree: a node they are in
// charge of whose ancestors they are not, with its project, its path and what
// a first glance needs (2026-11-22 plan, S2).
type MyRoadmapRoot struct {
	Node        RoadmapNode
	WorkspaceID uuid.UUID
	ProjectName string
	Ancestors   []RoadmapNodeRef
	// Subtree is the root and every node below it, earliest deadline first,
	// reduced for roadmaptime.Assemble, which picks its Now items.
	Subtree []roadmaptime.Node
	// WaitsOn: unfinished nodes outside the root that unfinished work inside
	// waits on. Blocking: unfinished nodes outside that wait on unfinished
	// work inside. Both by title.
	WaitsOn, Blocking []RoadmapLink
	// AssignedInside lists nodes explicitly owned by the actor beneath an
	// unowned root fallback (never under an intermediate owned ancestor).
	AssignedInside []AssignedNodeRef
}

// RoadmapLink is a node at the other end of a dependency, with its owner.
type RoadmapLink struct {
	ID        uuid.UUID
	Title     string
	Status    string
	OwnerName string
	// Restricted: the actor cannot open it, so Title is empty.
	Restricted bool
	Deadline   *time.Time
}

// inCharge is true for node n of project p when $2 owns n, or n is an unowned
// root and $2 is a plan writer of p: the project owner or a workspace admin
// (owner decision, 2026-11-22).
func inCharge(n, p string) string {
	return `(` + n + `.owner_user_id = $2 OR (` + n + `.parent_id IS NULL AND ` + n + `.owner_user_id IS NULL
		AND insideout._is_plan_writer(` + p + `, $2)))`
}

// ListMyRoadmapRoots returns the topmost nodes the actor is in charge of
// across the workspace's projects, ordered by project, then position
// (rv5-TREEB-04). Each person's tree is derived from the nodes they own
// (owner decision 1); an unowned root counts for its plan writers.
// ErrForbidden for a non-member.
func (s *Store) ListMyRoadmapRoots(ctx context.Context, actorID, workspaceID uuid.UUID) ([]MyRoadmapRoot, error) {
	return s.listMyRoadmapRoots(ctx, actorID, &workspaceID)
}

// ListAllMyRoadmapRoots is ListMyRoadmapRoots over every workspace the actor
// is a member of.
func (s *Store) ListAllMyRoadmapRoots(ctx context.Context, actorID uuid.UUID) ([]MyRoadmapRoot, error) {
	return s.listMyRoadmapRoots(ctx, actorID, nil)
}

func (s *Store) listMyRoadmapRoots(ctx context.Context, actorID uuid.UUID, workspaceID *uuid.UUID) ([]MyRoadmapRoot, error) {
	out := []MyRoadmapRoot{}
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if workspaceID != nil {
			if _, err := requireMember(ctx, tx, *workspaceID, actorID); err != nil {
				return err
			}
		}
		rows, err := tx.Query(ctx, `
			WITH RECURSIVE owned AS (
				SELECT n.id, n.parent_id, n.position, n.created_at, p.id AS project_id, p.title AS project_title, p.workspace_id
				FROM insideout.roadmap_nodes n JOIN insideout.projects p ON p.id = n.project_id
				WHERE n.project_id = ANY(ARRAY(SELECT insideout._my_project_ids()))
				  AND ($1::uuid IS NULL OR p.workspace_id = $1) AND insideout._is_member(p.workspace_id, $2)
				  AND `+inCharge("n", "p.id")+`
			), up AS (
				SELECT o.id AS start, o.parent_id AS id FROM owned o WHERE o.parent_id IS NOT NULL
				UNION ALL
				SELECT up.start, a.parent_id FROM up JOIN insideout.roadmap_nodes a ON a.id = up.id
				WHERE a.parent_id IS NOT NULL
			)
			SELECT o.id, o.project_title, o.workspace_id FROM owned o
			WHERE NOT EXISTS (
				SELECT 1 FROM up JOIN insideout.roadmap_nodes a ON a.id = up.id
				WHERE up.start = o.id AND `+inCharge("a", "a.project_id")+`
			)
			ORDER BY o.project_title, o.project_id, o.position, o.created_at`, workspaceID, actorID)
		if err != nil {
			return err
		}
		var ids []uuid.UUID
		var roots []MyRoadmapRoot
		for rows.Next() {
			var id uuid.UUID
			var r MyRoadmapRoot
			if err := rows.Scan(&id, &r.ProjectName, &r.WorkspaceID); err != nil {
				rows.Close()
				return err
			}
			ids, roots = append(ids, id), append(roots, r)
		}
		rows.Close()
		if err := rows.Err(); err != nil {
			return err
		}
		nodes, err := readNodeViewsTx(ctx, tx, actorID, ids)
		if err != nil {
			return err
		}
		paths, err := ancestorsTx(ctx, tx, ids)
		if err != nil {
			return err
		}
		for i, n := range nodes {
			roots[i].Node, roots[i].Ancestors = n, paths[n.ID]
		}
		if err := firstGlanceTx(ctx, tx, roots); err != nil {
			return err
		}
		if err := assignedInsideTx(ctx, tx, actorID, roots); err != nil {
			return err
		}
		out = append(out, roots...)
		return nil
	})
	if err != nil {
		return nil, err
	}
	return out, nil
}

// ancestorsTx returns each node's ancestors from the root down to its parent,
// in one query; a root maps to an empty path. The path shows where a node sits,
// so it names nodes the actor cannot open too.
func ancestorsTx(ctx context.Context, tx pgx.Tx, ids []uuid.UUID) (map[uuid.UUID][]RoadmapNodeRef, error) {
	out := make(map[uuid.UUID][]RoadmapNodeRef, len(ids))
	for _, id := range ids {
		out[id] = []RoadmapNodeRef{}
	}
	rows, err := tx.Query(ctx, `SELECT start, id, title, owner_id FROM insideout._node_path($1)`, ids)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var start uuid.UUID
		var a RoadmapNodeRef
		if err := rows.Scan(&start, &a.ID, &a.Title, &a.OwnerID); err != nil {
			return nil, err
		}
		out[start] = append(out[start], a)
	}
	return out, rows.Err()
}

// assignedInsideTx finds nodes explicitly assigned to actorID beneath roots
// that only matched via the unowned-root plan-writer fallback (stopping at
// any intermediate node already explicitly owned by actorID).
func assignedInsideTx(ctx context.Context, tx pgx.Tx, actorID uuid.UUID, roots []MyRoadmapRoot) error {
	var fallback []uuid.UUID
	byID := make(map[uuid.UUID]*MyRoadmapRoot)
	for i := range roots {
		r := &roots[i]
		if r.Node.ParentID == nil && r.Node.OwnerID == nil {
			fallback = append(fallback, r.Node.ID)
			byID[r.Node.ID] = r
		}
	}
	if len(fallback) == 0 {
		return nil
	}
	rows, err := tx.Query(ctx, `
		WITH RECURSIVE walk AS (
			SELECT n.parent_id AS root, n.id, n.title, n.status, n.deadline, n.owner_user_id, n.position, n.created_at,
			       ARRAY[n.parent_id, n.id] AS seen, (n.owner_user_id = $2) AS found
			FROM insideout.roadmap_nodes n
			WHERE n.parent_id = ANY($1)
			UNION ALL
			SELECT w.root, c.id, c.title, c.status, c.deadline, c.owner_user_id, c.position, c.created_at,
			       w.seen || c.id, (c.owner_user_id = $2)
			FROM walk w
			JOIN insideout.roadmap_nodes c ON c.parent_id = w.id
			WHERE w.found IS NOT TRUE AND NOT (c.id = ANY(w.seen))
		)
		SELECT DISTINCT ON (root, id) root, id, title, status, deadline
		FROM walk
		WHERE found
		ORDER BY root, id`, fallback, actorID)
	if err != nil {
		return err
	}
	defer rows.Close()
	for rows.Next() {
		var root uuid.UUID
		var a AssignedNodeRef
		if err := rows.Scan(&root, &a.ID, &a.Title, &a.Status, &a.Deadline); err != nil {
			return err
		}
		if r, ok := byID[root]; ok {
			r.AssignedInside = append(r.AssignedInside, a)
		}
	}
	return rows.Err()
}
