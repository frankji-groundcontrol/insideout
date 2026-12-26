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

// BranchCounts says what deleting a node would take along: what the refusal of
// DeleteRoadmapNode carries, for a question asked before it. It answers whoever
// may delete the node, and refuses the rest the same way.
func (s *Store) BranchCounts(ctx context.Context, actorID, nodeID uuid.UUID) (*ReplaceConflictError, error) {
	var b *doomedBranch
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		var err error
		b, err = doomedBranchTx(ctx, tx, actorID, nodeID)
		return err
	})
	if err != nil {
		return nil, err
	}
	return &b.counts, nil
}

// doomedBranch is a node that its caller may delete, and what goes with it.
type doomedBranch struct {
	projectID uuid.UUID
	parentID  *uuid.UUID
	title     string
	open      bool
	counts    ReplaceConflictError
}

func doomedBranchTx(ctx context.Context, tx pgx.Tx, actorID, nodeID uuid.UUID) (*doomedBranch, error) {
	var b doomedBranch
	if err := tx.QueryRow(ctx, `SELECT project_id, parent_id, title, insideout._page_open('task', id)
		FROM insideout.roadmap_nodes WHERE id = $1`, nodeID).Scan(&b.projectID, &b.parentID, &b.title, &b.open); err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return nil, ErrNotFound
		}
		return nil, err
	}
	if err := requireNodeManager(ctx, tx, nodeID, actorID); err != nil {
		return nil, err
	}
	var hidden int
	if err := tx.QueryRow(ctx, `SELECT insideout._hidden_nodes($1)`, nodeID).Scan(&hidden); err != nil {
		return nil, err
	}
	if hidden > 0 {
		return nil, ErrHiddenTasks
	}
	c := &b.counts
	if err := tx.QueryRow(ctx, `WITH RECURSIVE `+descendantsOf("$1")+`
		SELECT count(*), count(*) FILTER (WHERE n.status = 'done'), count(*) FILTER (WHERE n.status = 'validated'),
			(SELECT count(*) FROM insideout.roadmap_evidence e WHERE e.node_id IN (SELECT id FROM descendants))
		FROM insideout.roadmap_nodes n WHERE n.id IN (SELECT id FROM descendants)`, nodeID,
	).Scan(&c.LiveCount, &c.DoneCount, &c.ValidatedCount, &c.EvidenceCount); err != nil {
		return nil, err
	}
	c.History = c.EvidenceCount+c.DoneCount+c.ValidatedCount > 0
	return &b, nil
}

// deleteRoadmapNodeTx is DeleteRoadmapNode inside the caller's transaction; it
// returns the project.
func deleteRoadmapNodeTx(ctx context.Context, tx pgx.Tx, actorID, nodeID uuid.UUID, force bool) (uuid.UUID, error) {
	b, err := doomedBranchTx(ctx, tx, actorID, nodeID)
	if err != nil {
		return uuid.Nil, err
	}
	c, projectID := &b.counts, b.projectID
	if c.History && !force {
		return projectID, c
	}
	if _, err := tx.Exec(ctx, `DELETE FROM insideout.roadmap_nodes WHERE id = $1`, nodeID); err != nil {
		return projectID, err
	}
	if !c.History {
		return projectID, nil
	}
	// About the parent, so the note reaches those who see where the node was,
	// a restricted one unnamed.
	what := fmt.Sprintf("%q", b.title)
	if !b.open {
		what = "a restricted task"
	}
	_, err = addProjectUpdateTx(ctx, tx, actorID, projectID, "note",
		fmt.Sprintf("Deleted %s (%d nodes), discarding %s", what, c.LiveCount, discardedHistory(c)), b.parentID)
	return projectID, err
}

// discardedHistory names what a forced delete or rebuild threw away.
func discardedHistory(c *ReplaceConflictError) string {
	return fmt.Sprintf("%d evidence, %d done and %d validated", c.EvidenceCount, c.DoneCount, c.ValidatedCount)
}
