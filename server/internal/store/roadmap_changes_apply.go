package store

import (
	"context"
	"encoding/json"
	"errors"
	"slices"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// changeRun makes the changes of one list in one transaction, as the actor.
type changeRun struct {
	tx                 pgx.Tx
	actorID, projectID uuid.UUID
	refs               map[string]uuid.UUID // what each accepted add made
}

// try makes one change of a list being handed in. One that fails is rolled
// back alone, so the rest of the list is judged too.
func (r changeRun) try(ctx context.Context, c RoadmapChange) error {
	if err := r.checkSource(ctx, c.Source); err != nil {
		return err
	}
	step, err := r.tx.Begin(ctx)
	if err != nil {
		return err
	}
	defer step.Rollback(ctx)
	if _, err := (changeRun{step, r.actorID, r.projectID, r.refs}).apply(ctx, &ListedChange{RoadmapChange: c}); err != nil {
		return err
	}
	return step.Commit(ctx)
}

// apply makes one change, notes on it what undo needs, and answers the task it
// touched.
func (r changeRun) apply(ctx context.Context, c *ListedChange) (uuid.UUID, error) {
	if c.Action == "add" {
		return r.add(ctx, c)
	}
	id, err := r.task(ctx, c.TaskID)
	if err != nil {
		return id, err
	}
	was, before, err := taskStateTx(ctx, r.tx, id)
	if err != nil {
		return id, err
	}
	c.Before = before
	switch c.Action {
	case "edit":
		f, err := c.fields()
		if err != nil {
			return id, err
		}
		if err := updateRoadmapNodeTx(ctx, r.tx, r.actorID, id, f); err != nil {
			return id, err
		}
	case "move":
		return id, r.move(ctx, id, c)
	case "wait", "unwait":
		on, err := r.task(ctx, c.OnID)
		if err != nil {
			return id, err
		}
		if c.Action == "wait" {
			isNew, err := addDependencyTx(ctx, r.tx, r.actorID, id, on)
			if err == nil && !isNew {
				err = ErrChangeNothing
			}
			return id, err
		}
		if _, err = removeDependencyTx(ctx, r.tx, r.actorID, id, on); errors.Is(err, ErrNotFound) {
			err = ErrChangeNothing
		}
		return id, err
	default:
		return id, ErrValidation
	}
	if now, _, err := taskStateTx(ctx, r.tx, id); err != nil || now == was {
		return id, errors.Join(err, ErrChangeNothing)
	}
	return id, nil
}

func (r changeRun) add(ctx context.Context, c *ListedChange) (uuid.UUID, error) {
	parent, err := r.parent(ctx, c.ParentID)
	if err != nil {
		return uuid.Nil, err
	}
	f, err := c.fields()
	if err != nil || f.Title == nil {
		return uuid.Nil, errors.Join(err, ErrValidation)
	}
	description := ""
	if f.Description != nil {
		description = *f.Description
	}
	n, err := createRoadmapNodeTx(ctx, r.tx, r.actorID, r.projectID, parent, *f.Title, description)
	if err != nil {
		return uuid.Nil, err
	}
	if err := updateRoadmapNodeTx(ctx, r.tx, r.actorID, n.ID, f); err != nil {
		return n.ID, err
	}
	c.Made = &n.ID
	if c.Ref != "" {
		r.refs[c.Ref] = n.ID
	}
	return n.ID, nil
}

// move puts a task last under its new parent.
func (r changeRun) move(ctx context.Context, id uuid.UUID, c *ListedChange) error {
	parent, err := r.parent(ctx, c.ParentID)
	if err != nil {
		return err
	}
	was, err := parseBefore(c.Before)
	if err != nil {
		return err
	}
	if sameUser(was.ParentID, parent) {
		return ErrChangeNothing
	}
	var last int
	if err := r.tx.QueryRow(ctx, `SELECT COALESCE(MAX(position) + 1, 0) FROM insideout.roadmap_nodes
		WHERE project_id = $1 AND parent_id IS NOT DISTINCT FROM $2`, r.projectID, parent).Scan(&last); err != nil {
		return err
	}
	return moveRoadmapNodeTx(ctx, r.tx, r.actorID, id, parent, last)
}

// undo takes one accepted change back.
func (r changeRun) undo(ctx context.Context, c ListedChange) error {
	if c.Action == "add" {
		return r.undoAdd(ctx, *c.Made)
	}
	id, err := r.task(ctx, c.TaskID)
	if err != nil {
		return err
	}
	was, err := parseBefore(c.Before)
	if err != nil {
		return err
	}
	switch c.Action {
	case "edit":
		return r.restore(ctx, id, was.OwnerID, c.Before)
	case "move":
		err = moveRoadmapNodeTx(ctx, r.tx, r.actorID, id, was.ParentID, was.Position)
	default: // wait, unwait
		on, refErr := r.task(ctx, c.OnID)
		if refErr != nil {
			return ErrChangeStale
		}
		if c.Action == "wait" {
			_, err = removeDependencyTx(ctx, r.tx, r.actorID, id, on)
		} else {
			_, err = addDependencyTx(ctx, r.tx, r.actorID, id, on)
		}
	}
	if errors.Is(err, ErrNotFound) {
		return ErrChangeStale
	}
	return err
}

// undoAdd deletes a task the list made, unless work has gathered on it.
func (r changeRun) undoAdd(ctx context.Context, id uuid.UUID) error {
	var parent bool
	if err := r.tx.QueryRow(ctx, `SELECT insideout._has_children($1)`, id).Scan(&parent); err != nil {
		return err
	}
	if parent {
		return ErrChangeStale
	}
	_, err := deleteRoadmapNodeTx(ctx, r.tx, r.actorID, id, false)
	var history *ReplaceConflictError
	if errors.As(err, &history) {
		return ErrChangeStale
	}
	return err
}

// restore writes back what an edit replaced, where its date stood included.
func (r changeRun) restore(ctx context.Context, id uuid.UUID, owner *uuid.UUID, before json.RawMessage) error {
	if err := requireNodeWriter(ctx, r.tx, id, r.actorID); err != nil {
		return err
	}
	now, err := nodeOwnerTx(ctx, r.tx, id)
	if err != nil {
		return err
	}
	if !sameUser(now, owner) {
		if err := requireNodeManager(ctx, r.tx, id, r.actorID); err != nil {
			return err
		}
		kind := "delegate"
		if owner == nil {
			kind = "cleared"
		}
		if err := setNodeOwnerTx(ctx, r.tx, r.actorID, id, now, owner, kind, ""); err != nil {
			return err
		}
	}
	_, err = r.tx.Exec(ctx, `
		UPDATE insideout.roadmap_nodes n
		SET title = b.title, description = b.description, acceptance = b.acceptance,
		    prd_id = b.prd_id, prd_section = b.prd_section, prd_revision = b.prd_revision,
		    deadline = b.deadline, deadline_by = b.deadline_by, deadline_agreed_by = b.deadline_agreed_by,
		    first_deadline = b.first_deadline, deadline_suggested = b.deadline_suggested,
		    deadline_suggested_by = b.deadline_suggested_by, deadline_note = b.deadline_note, updated_by = $3
		FROM jsonb_populate_record(NULL::insideout.roadmap_nodes, $2) b WHERE n.id = $1`, id, before, r.actorID)
	return err
}

// task finds the task a change names: one an earlier change added, or one of
// this project's.
func (r changeRun) task(ctx context.Context, name string) (uuid.UUID, error) {
	if id, ok := r.refs[name]; ok {
		return id, nil
	}
	id, err := uuid.Parse(name)
	if err != nil {
		return id, ErrChangeRef
	}
	var here bool
	err = r.tx.QueryRow(ctx, `SELECT project_id = $2 FROM insideout.roadmap_nodes WHERE id = $1`, id, r.projectID).Scan(&here)
	if errors.Is(err, pgx.ErrNoRows) || (err == nil && !here) {
		return id, ErrNotFound
	}
	return id, err
}

func (r changeRun) parent(ctx context.Context, name string) (*uuid.UUID, error) {
	if name == "" {
		return nil, nil
	}
	id, err := r.task(ctx, name)
	return &id, err
}

// checkSource refuses a source that cannot be read, or a quote that is not in
// the PRD section it names, as committed or as written now.
func (r changeRun) checkSource(ctx context.Context, src ChangeSource) error {
	quote := foldQuote(src.Quote)
	switch src.Kind {
	case "said":
		if quote == "" {
			return ErrChangeSource
		}
		return nil
	case "task":
		if _, err := uuid.Parse(src.TaskID); err != nil {
			return ErrChangeSource
		}
		_, err := r.task(ctx, src.TaskID)
		if errors.Is(err, ErrNotFound) {
			return ErrChangeSource
		}
		return err
	case "prd":
	default:
		return ErrChangeSource
	}
	prd, err := uuid.Parse(src.PrdID)
	if (err != nil && src.PrdID != "") || quote == "" || !slices.Contains(PrdSectionKeys, src.Section) {
		return ErrChangeSource
	}
	var text string
	err = r.tx.QueryRow(ctx, `
		SELECT concat_ws(E'\n', p.sections->>$3, (SELECT rev.sections->>$3 FROM insideout.prd_commits c
		       JOIN insideout.prd_revisions rev ON rev.prd_id = c.prd_id AND rev.revision = c.revision
		       WHERE c.prd_id = p.id ORDER BY c.revision DESC LIMIT 1))
		FROM insideout.prds p JOIN insideout.projects pr ON pr.id = $1 AND pr.workspace_id = p.workspace_id
		WHERE p.id = COALESCE(NULLIF($2, '00000000-0000-0000-0000-000000000000'::uuid),
		      (SELECT id FROM insideout.prds WHERE project_id = $1 ORDER BY created_at DESC LIMIT 1))`,
		r.projectID, prd, src.Section).Scan(&text)
	if errors.Is(err, pgx.ErrNoRows) || (err == nil && !strings.Contains(foldQuote(text), quote)) {
		return ErrChangeSource
	}
	return err
}

// foldQuote drops what a quote may differ in: case, spacing and emphasis.
func foldQuote(s string) string {
	return strings.Join(strings.Fields(strings.ToLower(strings.NewReplacer("*", "", "_", "", "`", "").Replace(s))), " ")
}

// fields turns a change into a node edit; its reason is why an agreed date moves.
func (c RoadmapChange) fields() (RoadmapNodeFields, error) {
	f := RoadmapNodeFields{Title: c.Title, Description: c.Description, Acceptance: c.Acceptance, PrdSection: c.PrdSection, DeadlineReason: c.Reason}
	if c.Deadline != nil {
		if f.ClearDeadline = *c.Deadline == ""; !f.ClearDeadline {
			day, err := time.Parse(time.DateOnly, *c.Deadline)
			if err != nil {
				return f, ErrValidation
			}
			noon := day.Add(12 * time.Hour)
			f.Deadline = &noon
		}
	}
	for text, to := range map[*string]**uuid.UUID{c.OwnerID: &f.OwnerID, c.PrdID: &f.PrdID} {
		if text == nil || *text == "" {
			continue
		}
		id, err := uuid.Parse(*text)
		if err != nil {
			return f, ErrValidation
		}
		*to = &id
	}
	f.ClearOwner = c.OwnerID != nil && *c.OwnerID == ""
	return f, nil
}

type taskBefore struct {
	ParentID *uuid.UUID `json:"parent_id"`
	Position int        `json:"position"`
	OwnerID  *uuid.UUID `json:"owner_user_id"`
}

func parseBefore(raw json.RawMessage) (b taskBefore, err error) {
	return b, json.Unmarshal(raw, &b)
}

// taskStateTx reads what a change may replace in a task, with a fingerprint of
// it. The fingerprint leaves out the position: a sibling's move shifts that.
func taskStateTx(ctx context.Context, tx pgx.Tx, id uuid.UUID) (print string, state json.RawMessage, err error) {
	err = tx.QueryRow(ctx, `
		SELECT md5((s - 'position')::text), s FROM (SELECT to_jsonb(n) - ARRAY['id', 'project_id', 'created_at', 'updated_at', 'created_by', 'updated_by', 'meta'] AS s
		FROM insideout.roadmap_nodes n WHERE n.id = $1) x`, id).Scan(&print, &state)
	if errors.Is(err, pgx.ErrNoRows) {
		err = ErrNotFound
	}
	return print, state, err
}
