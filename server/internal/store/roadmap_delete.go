package store

import (
	"context"
	"errors"
	"fmt"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// ErrHiddenTasks refuses a delete that would take along tasks the actor cannot
// see. It matches ErrConflict.
var ErrHiddenTasks = fmt.Errorf("%w: this branch holds restricted tasks", ErrConflict)

// DeleteRoadmapNode removes a node; its subtree cascades via the parent_id
// FK's ON DELETE CASCADE, evidence with it. It takes a manager of the node
// (requireNodeManager): a delegate deletes below the node they were handed,
// never that node. A subtree holding evidence or done or validated nodes is
// deleted only with force, else ReplaceConflictError with History and the
// counts; a forced discard of history leaves a note in the project feed
// (rv5-TREEB-10). One that holds a task the actor cannot see is refused
// (ErrHiddenTasks), forced or not.
func (s *Store) DeleteRoadmapNode(ctx context.Context, actorID, nodeID uuid.UUID, force bool) error {
	var projectID uuid.UUID
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		var err error
		projectID, err = deleteRoadmapNodeTx(ctx, tx, actorID, nodeID, force)
		return err
	})
	if err != nil {
		return err
	}
	s.noteRoadmapChange(projectID)
	return nil
}

// deleteRoadmapNodeTx is DeleteRoadmapNode inside the caller's transaction; it
// returns the project.
func deleteRoadmapNodeTx(ctx context.Context, tx pgx.Tx, actorID, nodeID uuid.UUID, force bool) (uuid.UUID, error) {
	var projectID uuid.UUID
	var title string
	var parentID *uuid.UUID
	var open bool
	if err := tx.QueryRow(ctx, `SELECT project_id, parent_id, title, insideout._page_open('task', id)
		FROM insideout.roadmap_nodes WHERE id = $1`, nodeID).Scan(&projectID, &parentID, &title, &open); err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return projectID, ErrNotFound
		}
		return projectID, err
	}
	if err := requireNodeManager(ctx, tx, nodeID, actorID); err != nil {
		return projectID, err
	}
	var hidden int
	if err := tx.QueryRow(ctx, `SELECT insideout._hidden_nodes($1)`, nodeID).Scan(&hidden); err != nil {
		return projectID, err
	}
	if hidden > 0 {
		return projectID, ErrHiddenTasks
	}
	var c ReplaceConflictError
	if err := tx.QueryRow(ctx, `WITH RECURSIVE `+descendantsOf("$1")+`
		SELECT count(*), count(*) FILTER (WHERE n.status = 'done'), count(*) FILTER (WHERE n.status = 'validated'),
			(SELECT count(*) FROM insideout.roadmap_evidence e WHERE e.node_id IN (SELECT id FROM descendants))
		FROM insideout.roadmap_nodes n WHERE n.id IN (SELECT id FROM descendants)`, nodeID,
	).Scan(&c.LiveCount, &c.DoneCount, &c.ValidatedCount, &c.EvidenceCount); err != nil {
		return projectID, err
	}
	history := c.EvidenceCount+c.DoneCount+c.ValidatedCount > 0
	if history && !force {
		c.History = true
		return projectID, &c
	}
	if _, err := tx.Exec(ctx, `DELETE FROM insideout.roadmap_nodes WHERE id = $1`, nodeID); err != nil {
		return projectID, err
	}
	if !history {
		return projectID, nil
	}
	// About the parent, so the note reaches those who see where the node was,
	// a restricted one unnamed.
	what := fmt.Sprintf("%q", title)
	if !open {
		what = "a restricted task"
	}
	_, err := addProjectUpdateTx(ctx, tx, actorID, projectID, "note",
		fmt.Sprintf("Deleted %s (%d nodes), discarding %s", what, c.LiveCount, discardedHistory(&c)), parentID)
	return projectID, err
}

// discardedHistory names what a forced delete or rebuild threw away.
func discardedHistory(c *ReplaceConflictError) string {
	return fmt.Sprintf("%d evidence, %d done and %d validated", c.EvidenceCount, c.DoneCount, c.ValidatedCount)
}
