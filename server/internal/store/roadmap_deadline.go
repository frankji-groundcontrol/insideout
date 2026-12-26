package store

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/frankji-groundcontrol/insideout/server/internal/roadmaptime"
)

// Dates two sides agree on (docs/architecture/roadmap-tree.md, "Deadlines"):
// the person in charge of a task, and whoever can change what it hangs from.

var (
	// ErrDeadlineSuggest: the date is not the actor's alone to move.
	ErrDeadlineSuggest = errors.New("suggest another date")
	// ErrDeadlineReason: an agreed date moves with a reason only.
	ErrDeadlineReason = errors.New("moving an agreed date needs a reason")
	// ErrDeadlineChanged: the answer names a date that is no longer there.
	ErrDeadlineChanged = errors.New("the date changed since")
)

// DeadlineAgreement is where the two sides of one task's date stand.
type DeadlineAgreement struct {
	By     *uuid.UUID // who gave the date; nil for one from before agreements
	ByName string
	Agreed bool
	Waits  bool // for the other side to agree
	MaySet bool // the reader moves the date themselves; else they suggest
	// First is the first date the sides agreed on, kept through every move.
	First           *time.Time
	Suggested       *time.Time
	SuggestedBy     *uuid.UUID
	SuggestedByName string
	Note            string // why it was last moved, or another date suggested
	// Answer is what waits for the reader: "agree" to the date, "decide" on
	// the suggested one, or "".
	Answer string
}

// deadlineState is one task's agreement with the sides it is between.
type deadlineState struct {
	DeadlineAgreement
	projectID                uuid.UUID
	title, status            string
	deadline                 *time.Time
	agreedBy                 *uuid.UUID
	inCharge                 *uuid.UUID
	inChargeName             string
	chargeAbove, callerAbove bool // above the task: the person in charge, the reader
}

func (d *deadlineState) isInCharge(id *uuid.UUID) bool {
	return id != nil && d.inCharge != nil && *id == *d.inCharge
}

// deadlineStatesTx reads the given tasks' dates as the actor sees them.
func deadlineStatesTx(ctx context.Context, tx pgx.Tx, actorID uuid.UUID, ids []uuid.UUID) (map[uuid.UUID]deadlineState, error) {
	rows, err := tx.Query(ctx, `
		SELECT n.id, n.project_id, n.title, n.status, n.deadline, n.deadline_by, COALESCE(b.username, ''), n.deadline_agreed_by,
		       n.first_deadline, n.deadline_suggested, n.deadline_suggested_by, COALESCE(g.username, ''), n.deadline_note,
		       s.in_charge, s.in_charge_name, s.in_charge_above, s.caller_above
		FROM insideout._deadline_sides($1) s JOIN insideout.roadmap_nodes n ON n.id = s.id
		LEFT JOIN insideout.users b ON b.id = n.deadline_by
		LEFT JOIN insideout.users g ON g.id = n.deadline_suggested_by`, ids)
	if err != nil {
		return nil, err
	}
	out := make(map[uuid.UUID]deadlineState, len(ids))
	defer rows.Close()
	for rows.Next() {
		var id uuid.UUID
		var d deadlineState
		if err := rows.Scan(&id, &d.projectID, &d.title, &d.status, &d.deadline, &d.By, &d.ByName, &d.agreedBy,
			&d.First, &d.Suggested, &d.SuggestedBy, &d.SuggestedByName, &d.Note,
			&d.inCharge, &d.inChargeName, &d.chargeAbove, &d.callerAbove); err != nil {
			return nil, err
		}
		d.Agreed = d.deadline != nil && d.isInCharge(d.agreedBy)
		d.Waits, d.MaySet = d.waits(), d.maySet(actorID)
		d.Answer = d.answerFor(actorID)
		out[id] = d
	}
	return out, rows.Err()
}

// waits is whether the side that did not give the date has yet to agree.
// Someone who is both sides has nobody to ask.
func (d *deadlineState) waits() bool {
	return d.deadline != nil && !d.Agreed && d.By != nil && d.inCharge != nil && d.Suggested == nil &&
		!roadmaptime.Finished(d.status) && !(d.isInCharge(d.By) && d.chargeAbove)
}

// maySet is whether a person moves the date themselves; else they suggest.
func (d *deadlineState) maySet(actor uuid.UUID) bool {
	return d.callerAbove || (!d.Agreed && (d.By == nil || *d.By == actor))
}

// answerFor is what the date waits for from a person: the side that did not
// give it agrees, and a suggestion is for the side above.
func (d *deadlineState) answerFor(actor uuid.UUID) string {
	switch {
	case d.Suggested != nil && d.callerAbove && !roadmaptime.Finished(d.status):
		return "decide"
	case d.Waits && *d.By != actor && (d.isInCharge(&actor) || (d.callerAbove && d.isInCharge(d.By))):
		return "agree"
	}
	return ""
}

// attachAgreementsTx sets the agreement of each node with a date, or one
// suggested. A date nobody is on record for carries none.
func attachAgreementsTx(ctx context.Context, tx pgx.Tx, actorID uuid.UUID, nodes []RoadmapNode) error {
	ids := make([]uuid.UUID, len(nodes))
	for i, n := range nodes {
		ids[i] = n.ID
	}
	rows, err := tx.Query(ctx, `SELECT id FROM insideout.roadmap_nodes WHERE id = ANY($1)
		AND (deadline_by IS NOT NULL OR deadline_suggested IS NOT NULL OR first_deadline IS NOT NULL)`, ids)
	if err != nil {
		return err
	}
	if ids, err = pgx.CollectRows(rows, pgx.RowTo[uuid.UUID]); err != nil || len(ids) == 0 {
		return err
	}
	states, err := deadlineStatesTx(ctx, tx, actorID, ids)
	if err != nil {
		return err
	}
	for i, n := range nodes {
		if d, ok := states[n.ID]; ok {
			nodes[i].Agreement = &d.DeadlineAgreement
		}
	}
	return nil
}

func deadlineStateTx(ctx context.Context, tx pgx.Tx, actorID, nodeID uuid.UUID) (*deadlineState, error) {
	states, err := deadlineStatesTx(ctx, tx, actorID, []uuid.UUID{nodeID})
	if err != nil {
		return nil, err
	}
	d, ok := states[nodeID]
	if !ok {
		return nil, ErrNotFound
	}
	return &d, nil
}

func sameDay(a, b *time.Time) bool {
	return (a == nil && b == nil) || (a != nil && b != nil && roadmaptime.Day(*a).Equal(roadmaptime.Day(*b)))
}

func dayText(t *time.Time) string {
	if t == nil {
		return "no date"
	}
	return t.UTC().Format(time.DateOnly)
}

// setDeadlineTx writes the date a node edit asks for, for an actor who may
// edit the node. A date someone else gave, or both sides agreed on, is moved
// from above only, and an agreed one with a reason, on the record; the other
// side is then asked again.
func setDeadlineTx(ctx context.Context, tx pgx.Tx, actorID, nodeID uuid.UUID, f RoadmapNodeFields) error {
	if f.Deadline == nil && !f.ClearDeadline {
		return nil
	}
	to := f.Deadline
	if f.ClearDeadline {
		to = nil
	}
	d, err := deadlineStateTx(ctx, tx, actorID, nodeID)
	if err != nil {
		return err
	}
	if sameDay(d.deadline, to) {
		return nil
	}
	if !d.callerAbove && (d.Agreed || (d.By != nil && *d.By != actorID)) {
		return ErrDeadlineSuggest
	}
	if d.Agreed && f.DeadlineReason == "" {
		return ErrDeadlineReason
	}
	by := &actorID
	if to == nil {
		by = nil
	}
	if err := writeDeadlineTx(ctx, tx, `deadline = $2, deadline_by = $3, deadline_agreed_by = NULL, deadline_suggested = NULL,
		deadline_suggested_by = NULL, deadline_note = $4, updated_by = $5`, nodeID, to, by, f.DeadlineReason, actorID); err != nil || !d.Agreed {
		return err
	}
	return addNodeUpdateTx(ctx, tx, actorID, d.projectID, nodeID, "node_deadline",
		fmt.Sprintf("Moved the date of %q from %s to %s: %s", d.title, dayText(d.deadline), dayText(to), f.DeadlineReason))
}

// writeDeadlineTx runs one UPDATE of a node; row-level security answers one the
// actor may not make with no row.
func writeDeadlineTx(ctx context.Context, tx pgx.Tx, set string, args ...any) error {
	tag, err := tx.Exec(ctx, `UPDATE insideout.roadmap_nodes SET `+set+` WHERE id = $1`, args...)
	if err == nil && tag.RowsAffected() == 0 {
		return ErrForbidden
	}
	return err
}

// DeadlineAnswer is one step of the two sides: "agree" to the date in force,
// "suggest" another, "accept" the suggested one or "decline" it (whoever
// suggested it may take it back). Date is the day it is about, so nobody
// answers one that has just changed; Note says why, for a suggestion.
type DeadlineAnswer struct {
	Action string
	Date   time.Time
	Note   string
}

// AnswerDeadline takes one step on a node's date. ErrForbidden when it is not
// the actor's to take.
func (s *Store) AnswerDeadline(ctx context.Context, actorID, nodeID uuid.UUID, a DeadlineAnswer) (*RoadmapNode, error) {
	var n *RoadmapNode
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := requireNodeWriter(ctx, tx, nodeID, actorID); err != nil {
			return err
		}
		// Holds the row, so what is read next is still true when it is answered.
		if err := writeDeadlineTx(ctx, tx, `updated_by = $2`, nodeID, actorID); err != nil {
			return err
		}
		d, err := deadlineStateTx(ctx, tx, actorID, nodeID)
		if err != nil {
			return err
		}
		said, err := d.applyTx(ctx, tx, actorID, nodeID, a)
		if err != nil {
			return err
		}
		if said != "" {
			if err := addNodeUpdateTx(ctx, tx, actorID, d.projectID, nodeID, "node_deadline", said); err != nil {
				return err
			}
		}
		n, err = readNodeViewTx(ctx, tx, actorID, nodeID)
		return err
	})
	if err != nil {
		return nil, err
	}
	s.noteRoadmapChange(n.ProjectID)
	return n, nil
}

const clearSuggestion = `deadline_suggested = NULL, deadline_suggested_by = NULL, deadline_note = ''`

// applyTx writes one answer and returns its feed text.
func (d *deadlineState) applyTx(ctx context.Context, tx pgx.Tx, actorID, nodeID uuid.UUID, a DeadlineAnswer) (string, error) {
	about := d.Suggested
	if a.Action == "agree" {
		about = d.deadline
	}
	if a.Action != "suggest" && (about == nil || !sameDay(about, &a.Date)) {
		return "", ErrDeadlineChanged
	}
	switch a.Action {
	case "agree":
		gave := d.By != nil && *d.By == actorID
		if d.Agreed || gave || d.inCharge == nil || !(d.isInCharge(&actorID) || (d.callerAbove && d.isInCharge(d.By))) {
			return "", ErrForbidden
		}
		return fmt.Sprintf("Agreed on %s for %q", dayText(about), d.title),
			writeDeadlineTx(ctx, tx, `deadline_agreed_by = $2, first_deadline = COALESCE(first_deadline, deadline), `+clearSuggestion, nodeID, d.inCharge)
	case "suggest":
		if sameDay(d.deadline, &a.Date) {
			return "", ErrDeadlineChanged
		}
		return fmt.Sprintf("Suggested %s for %q instead of %s: %s", dayText(&a.Date), d.title, dayText(d.deadline), a.Note),
			writeDeadlineTx(ctx, tx, `deadline_suggested = $2, deadline_suggested_by = $3, deadline_note = $4`, nodeID, a.Date, actorID, a.Note)
	case "accept":
		if !d.callerAbove {
			return "", ErrForbidden
		}
		// It binds the person in charge only when it was their date, or their
		// answer; else it is a new date for them to agree to.
		by, agreed := &actorID, (*uuid.UUID)(nil)
		if d.isInCharge(d.SuggestedBy) {
			by, agreed = d.SuggestedBy, d.inCharge
		} else if d.isInCharge(&actorID) {
			agreed = d.inCharge
		}
		return fmt.Sprintf("Accepted %s for %q instead of %s", dayText(about), d.title, dayText(d.deadline)),
			writeDeadlineTx(ctx, tx, `deadline = $2, deadline_by = $3, deadline_agreed_by = $4,
				first_deadline = CASE WHEN $4::uuid IS NULL THEN first_deadline ELSE COALESCE(first_deadline, $2) END, `+clearSuggestion,
				nodeID, about, by, agreed)
	case "decline":
		if !d.callerAbove && (d.SuggestedBy == nil || *d.SuggestedBy != actorID) {
			return "", ErrForbidden
		}
		return fmt.Sprintf("Kept %s for %q, not %s", dayText(d.deadline), d.title, dayText(about)),
			writeDeadlineTx(ctx, tx, clearSuggestion, nodeID)
	}
	return "", ErrValidation
}
