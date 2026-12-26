package store

import (
	"context"
	"encoding/json"
	"errors"

	"github.com/google/uuid"
)

// ErrChangeHolds is a "remove" of a task whose loss an undo could not make good.
var ErrChangeHolds = errors.New("this task has sub-tasks, finished work, evidence or its own access rule, so only a person can delete it, on the roadmap")

// removedTask is a deleted task as undo puts it back: the row and its links.
// Who handed it to whom before is not kept, nor which feed lines named it.
type removedTask struct {
	Row   json.RawMessage `json:"row"`
	Links []taskLink      `json:"links"`
}

type taskLink struct {
	NodeID      uuid.UUID `json:"node_id"`
	DependsOnID uuid.UUID `json:"depends_on_id"`
}

// remove deletes a bare task and notes on the change what undo needs.
func (r changeRun) remove(ctx context.Context, id uuid.UUID, c *ListedChange) error {
	var was removedTask
	var holds bool
	if err := r.tx.QueryRow(ctx, `
		SELECT to_jsonb(n), n.restricted OR insideout._has_children(n.id),
		       COALESCE((SELECT jsonb_agg(jsonb_build_object('node_id', d.node_id, 'depends_on_id', d.depends_on_id))
		                 FROM insideout.roadmap_dependencies d WHERE n.id IN (d.node_id, d.depends_on_id)), '[]')
		FROM insideout.roadmap_nodes n WHERE n.id = $1`, id).Scan(&was.Row, &holds, &was.Links); err != nil {
		return err
	}
	if holds {
		return ErrChangeHolds
	}
	_, err := deleteRoadmapNodeTx(ctx, r.tx, r.actorID, id, false)
	var history *ReplaceConflictError
	if errors.As(err, &history) {
		return ErrChangeHolds
	}
	if err != nil {
		return err
	}
	c.Before, err = json.Marshal(was)
	return err
}

// putBack undoes a remove, under the same id.
func (r changeRun) putBack(ctx context.Context, c ListedChange) error {
	var was removedTask
	if err := json.Unmarshal(c.Before, &was); err != nil {
		return err
	}
	row, err := parseBefore(was.Row)
	if err != nil {
		return err
	}
	id := uuid.MustParse(c.TaskID)
	if row.ParentID != nil {
		if _, err := r.task(ctx, row.ParentID.String()); errors.Is(err, ErrNotFound) {
			return ErrChangeStale
		}
	}
	if err := requireWriterUnder(ctx, r.tx, r.projectID, row.ParentID, r.actorID); err != nil {
		return err
	}
	// The app may only add a task in the actor's own name.
	if _, err := r.tx.Exec(ctx, `
		INSERT INTO insideout.roadmap_nodes SELECT (jsonb_populate_record(NULL::insideout.roadmap_nodes,
			$1::jsonb || jsonb_build_object('created_by', $2::uuid, 'updated_by', $2::uuid))).*`, was.Row, r.actorID); err != nil {
		return err
	}
	if row.OwnerID != nil {
		if err := recordOwnerChangeTx(ctx, r.tx, r.actorID, id, nil, row.OwnerID, "delegate", ""); err != nil {
			return err
		}
	}
	for _, l := range was.Links {
		if _, err := addDependencyTx(ctx, r.tx, r.actorID, l.NodeID, l.DependsOnID); err != nil {
			if errors.Is(err, ErrNotFound) {
				return ErrChangeStale
			}
			return err
		}
	}
	return nil
}
