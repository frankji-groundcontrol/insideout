package store

import (
	"context"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// DeadlineItem is one unfinished task the reader answers for, with whoever is
// in charge of it.
type DeadlineItem struct {
	Node         RoadmapNode
	WorkspaceID  uuid.UUID
	ProjectName  string
	Path         []RoadmapNodeRef
	InCharge     *uuid.UUID
	InChargeName string
}

// DeadlineFilter narrows ListDeadlines; nil fields do not.
type DeadlineFilter struct{ WorkspaceID, ProjectID, PersonID *uuid.UUID }

// ListDeadlines returns the unfinished tasks the actor manages, over every
// workspace of theirs, the earliest date first. A branch is listed when it has
// a date of its own; a task without one is listed when nothing hangs below it.
func (s *Store) ListDeadlines(ctx context.Context, actorID uuid.UUID, f DeadlineFilter) ([]DeadlineItem, error) {
	out := []DeadlineItem{}
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if f.WorkspaceID != nil {
			if _, err := requireMember(ctx, tx, *f.WorkspaceID, actorID); err != nil {
				return ErrNotFound
			}
		}
		rows, err := tx.Query(ctx, `
			SELECT n.id, p.workspace_id, p.title FROM insideout.roadmap_nodes n JOIN insideout.projects p ON p.id = n.project_id
			WHERE n.project_id = ANY(ARRAY(SELECT insideout._my_project_ids())) AND n.status `+unfinished+`
			  AND ($2::uuid IS NULL OR p.workspace_id = $2) AND ($3::uuid IS NULL OR p.id = $3)
			  AND (n.deadline IS NOT NULL OR n.deadline_suggested IS NOT NULL OR NOT insideout._has_children(n.id))
			  AND insideout._node_level(n.id, n.parent_id, n.project_id, n.owner_user_id, n.restricted, $1) = 3
			ORDER BY n.deadline NULLS LAST, p.title, n.created_at, n.id`, actorID, f.WorkspaceID, f.ProjectID)
		if err != nil {
			return err
		}
		var ids []uuid.UUID
		var id uuid.UUID
		var it DeadlineItem
		items := map[uuid.UUID]DeadlineItem{}
		if _, err := pgx.ForEachRow(rows, []any{&id, &it.WorkspaceID, &it.ProjectName}, func() error {
			ids, items[id] = append(ids, id), it
			return nil
		}); err != nil {
			return err
		}
		states, err := deadlineStatesTx(ctx, tx, actorID, ids)
		if err != nil {
			return err
		}
		if f.PersonID != nil {
			kept := ids[:0]
			for _, id := range ids {
				if d := states[id]; d.isInCharge(f.PersonID) {
					kept = append(kept, id)
				}
			}
			ids = kept
		}
		nodes, err := readNodeViewsTx(ctx, tx, actorID, ids)
		if err != nil {
			return err
		}
		paths, err := ancestorsTx(ctx, tx, ids)
		if err != nil {
			return err
		}
		for _, n := range nodes {
			it, d := items[n.ID], states[n.ID]
			it.Node, it.Path, it.InCharge, it.InChargeName = n, paths[n.ID], d.inCharge, d.inChargeName
			out = append(out, it)
		}
		return nil
	})
	return out, err
}
