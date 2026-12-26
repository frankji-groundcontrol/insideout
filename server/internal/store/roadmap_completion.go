package store

import (
	"context"
	"fmt"
	"strings"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// requireDoneEvidenceOrReason enforces the completion rule on the moves that
// mark work finished: a node goes to done with at least one linked evidence
// row, or a reason in the person's own words stored on this write.
// Every other transition is left alone, and a reason sent beside one of
// those is not written. A reason already stored from an earlier completion
// does not excuse a later one.
func requireDoneEvidenceOrReason(ctx context.Context, tx pgx.Tx, nodeID uuid.UUID, from string, f *RoadmapNodeFields) error {
	if f.Status == nil || from == *f.Status || *f.Status != "done" {
		f.CompletionReason = nil
		return nil
	}
	reason := ""
	if f.CompletionReason != nil {
		reason = strings.TrimSpace(*f.CompletionReason)
	}
	var evidenced bool
	if err := tx.QueryRow(ctx, `
		SELECT EXISTS (SELECT 1 FROM insideout.roadmap_evidence WHERE node_id = $1)`,
		nodeID).Scan(&evidenced); err != nil {
		return err
	}
	if reason == "" {
		if !evidenced {
			return fmt.Errorf("%w: moving to done needs linked evidence or a completion reason", ErrValidation)
		}
		f.CompletionReason = nil
		return nil
	}
	if utf8.RuneCountInString(reason) > 2000 {
		return fmt.Errorf("%w: a completion reason has at most 2000 characters", ErrValidation)
	}
	f.CompletionReason = &reason
	return nil
}

// claimStartedLeaf gives work in progress its one human owner (PRODUCT.md,
// rv5-FEAT-05): when an ownerless leaf moves to in_progress and the write
// would leave it with no owner (none today, or this write clears it), the
// actor becomes its owner.
func claimStartedLeaf(ctx context.Context, tx pgx.Tx, nodeID, actorID uuid.UUID, from string, owner *uuid.UUID, f *RoadmapNodeFields) error {
	if f.Status == nil || *f.Status != "in_progress" || from == "in_progress" {
		return nil
	}
	named := f.OwnerID != nil && *f.OwnerID != uuid.Nil
	if named || (owner != nil && !f.ClearOwner && f.OwnerID == nil) {
		return nil
	}
	var leaf bool
	if err := tx.QueryRow(ctx, `SELECT NOT insideout._has_children($1)`,
		nodeID).Scan(&leaf); err != nil || !leaf {
		return err
	}
	f.OwnerID, f.ClearOwner = &actorID, false
	return nil
}

// legalStatusTransitions is the node status machine: the documented flow a
// leaf may walk, with a short cut for work that was finished without anyone
// marking its start. Unchanged status is always allowed; anything else must be
// listed here or the update is refused. 'validated' is deliberately absent
// as a target: entering it takes the human confirm in ValidateRoadmapNode
// (with a reason); leaving it reopens the node like done.
var legalStatusTransitions = map[string][]string{
	"locked":      {"pending"},
	"pending":     {"in_progress", "done", "locked"},
	"in_progress": {"done", "pending"},
	"done":        {"in_progress"},
	"validated":   {"in_progress"},
}

func statusTransitionAllowed(from, to string) bool {
	if from == to {
		return true
	}
	for _, next := range legalStatusTransitions[from] {
		if next == to {
			return true
		}
	}
	return false
}
