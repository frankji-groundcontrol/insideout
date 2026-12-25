package store

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// Change lists (docs/architecture/roadmap-tree.md, "Change lists"): what the
// coach or an agent suggests changing in a plan. The person it was made for
// ticks what to accept; that lands at once, under their rights, and can be
// undone while nobody touched it since.

var (
	// ErrChangeSource is a change whose source is missing or does not say it.
	ErrChangeSource = errors.New("a change needs a source that can be read: a PRD section and a quote from it, a task, or the person's own words")
	// ErrChangeRef is a change that names an added task which is not there.
	ErrChangeRef = errors.New("this change needs a task that another change adds")
	// ErrChangeStale is a task that was changed since the list was made, or
	// since it was accepted.
	ErrChangeStale = errors.New("this task has changed since")
	// ErrChangeNothing is a change that would change nothing.
	ErrChangeNothing = errors.New("this change would change nothing")
	// ErrChangesDecided is a list that was decided already.
	ErrChangesDecided = errors.New("this list was decided already")
	// ErrChangesNotUndoable is a list with nothing accepted, or undone already.
	ErrChangesNotUndoable = errors.New("there is nothing to undo in this list")
)

// RoadmapChange is one suggested change. A task is named by its id, or by the
// Ref of an "add" earlier in the list. Nil fields are left alone.
type RoadmapChange struct {
	Action      string       `json:"action"` // add, edit, move, wait or unwait
	Ref         string       `json:"ref,omitempty"`
	TaskID      string       `json:"taskId,omitempty"`
	ParentID    string       `json:"parentId,omitempty"` // "" is the top of the plan
	OnID        string       `json:"onId,omitempty"`
	Title       *string      `json:"title,omitempty"`
	Description *string      `json:"description,omitempty"`
	Acceptance  *string      `json:"acceptance,omitempty"`
	Deadline    *string      `json:"deadline,omitempty"` // YYYY-MM-DD, "" for none
	OwnerID     *string      `json:"ownerId,omitempty"`  // "" for nobody
	PrdID       *string      `json:"prdId,omitempty"`
	PrdSection  *string      `json:"prdSection,omitempty"`
	Reason      string       `json:"reason"`
	Source      ChangeSource `json:"source"`
}

// ChangeSource is what a change rests on: "prd" (a section and a quote found in
// it), "task" (a task of the plan) or "said" (the person's own words).
type ChangeSource struct {
	Kind    string `json:"kind"`
	PrdID   string `json:"prdId,omitempty"`
	Section string `json:"section,omitempty"`
	TaskID  string `json:"taskId,omitempty"`
	Quote   string `json:"quote,omitempty"`
}

// ListedChange is a change as stored, with what became of it.
type ListedChange struct {
	RoadmapChange
	Accepted bool       `json:"accepted,omitempty"`
	Made     *uuid.UUID `json:"made,omitempty"` // the task an accepted add made
	// Seen is the task's fingerprint when the list was made; Before the task as
	// the accepted change found it.
	Seen   string          `json:"seen,omitempty"`
	Before json.RawMessage `json:"before,omitempty"`
}

type RoadmapChangeList struct {
	ID, ProjectID uuid.UUID
	Summary       string
	Changes       []ListedChange
	CreatedAt     time.Time
	DecidedAt     *time.Time
	UndoneAt      *time.Time
	// Titles names the tasks the changes are about, those the reader can open.
	Titles map[string]string

	after map[string]string
}

// ChangeProblems says which changes of a list cannot be made, and why.
type ChangeProblems []ChangeProblem

type ChangeProblem struct {
	Change int // its place in the list, from 0
	Err    error
}

func (p ChangeProblems) Error() string {
	return fmt.Sprintf("change %d: %v", p[0].Change+1, p[0].Err)
}

// ProposeRoadmapChanges stores a list for the actor to decide on. The whole
// list is first made and rolled back, so one that asks for what the actor
// could not do themselves is refused (ChangeProblems) before anyone reads it.
func (s *Store) ProposeRoadmapChanges(ctx context.Context, actorID, projectID uuid.UUID, summary string, changes []RoadmapChange) (*RoadmapChangeList, error) {
	var out *RoadmapChangeList
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if _, err := projectWorkspace(ctx, tx, projectID); err != nil {
			return err
		}
		listed := make([]ListedChange, len(changes))
		var problems ChangeProblems
		trial, err := tx.Begin(ctx)
		if err != nil {
			return err
		}
		for i, c := range changes {
			listed[i].RoadmapChange = c
			if id, err := uuid.Parse(c.TaskID); err == nil {
				// ErrNotFound is the trial's to report.
				if listed[i].Seen, _, err = taskStateTx(ctx, tx, id); err != nil && !errors.Is(err, ErrNotFound) {
					return err
				}
			}
		}
		run := changeRun{tx: trial, actorID: actorID, projectID: projectID, refs: map[string]uuid.UUID{}}
		for i, c := range changes {
			if err := run.try(ctx, c); err != nil {
				problems = append(problems, ChangeProblem{i, err})
			}
		}
		if len(problems) > 0 {
			return problems
		}
		if err := trial.Rollback(ctx); err != nil {
			return err
		}
		var id uuid.UUID
		if err := tx.QueryRow(ctx, `INSERT INTO insideout.roadmap_change_lists (project_id, user_id, summary, changes)
			VALUES ($1, $2, $3, $4) RETURNING id`, projectID, actorID, summary, listed).Scan(&id); err != nil {
			return err
		}
		out, err = readChangeListTx(ctx, tx, id, "")
		return err
	})
	return out, err
}

// ListRoadmapChanges returns the actor's own lists for a project, newest first.
func (s *Store) ListRoadmapChanges(ctx context.Context, actorID, projectID uuid.UUID) ([]RoadmapChangeList, error) {
	var out []RoadmapChangeList
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if _, err := projectWorkspace(ctx, tx, projectID); err != nil {
			return err
		}
		var err error
		out, err = changeListsTx(ctx, tx, `project_id = $1 ORDER BY created_at DESC, id LIMIT 20`, projectID)
		return err
	})
	return out, err
}

// DecideRoadmapChanges makes the accepted changes (by place in the list) in one
// transaction and closes the list; accepting none turns all of it down.
func (s *Store) DecideRoadmapChanges(ctx context.Context, actorID, listID uuid.UUID, accept []int) (*RoadmapChangeList, error) {
	return s.closeChangeList(ctx, actorID, listID, func(tx pgx.Tx, l *RoadmapChangeList) error {
		if l.DecidedAt != nil {
			return ErrChangesDecided
		}
		run := changeRun{tx: tx, actorID: actorID, projectID: l.ProjectID, refs: map[string]uuid.UUID{}}
		var problems ChangeProblems
		// Every task is compared before the first change touches one.
		for i := range l.Changes {
			c := &l.Changes[i]
			if c.Accepted = slices.Contains(accept, i); !c.Accepted || c.Seen == "" {
				continue
			}
			if now, _, err := taskStateTx(ctx, tx, uuid.MustParse(c.TaskID)); err != nil || now != c.Seen {
				problems = append(problems, ChangeProblem{i, ErrChangeStale})
			}
		}
		if len(problems) > 0 {
			return problems
		}
		touched := map[uuid.UUID]bool{}
		for i := range l.Changes {
			c := &l.Changes[i]
			if !c.Accepted {
				continue
			}
			id, err := run.apply(ctx, c)
			if err != nil {
				return ChangeProblems{{i, err}}
			}
			touched[id] = true
		}
		after := map[string]string{}
		for id := range touched {
			now, _, err := taskStateTx(ctx, tx, id)
			if err != nil {
				return err
			}
			after[id.String()] = now
		}
		if len(touched) > 0 {
			if err := noteChangesTx(ctx, tx, actorID, l, "Accepted"); err != nil {
				return err
			}
		}
		_, err := tx.Exec(ctx, `UPDATE insideout.roadmap_change_lists SET changes = $2, after = $3, decided_at = now() WHERE id = $1`,
			l.ID, l.Changes, after)
		return err
	})
}

// UndoRoadmapChanges takes back an accepted list, last change first. It is
// refused (ErrChangeStale) once one of its tasks was changed since.
func (s *Store) UndoRoadmapChanges(ctx context.Context, actorID, listID uuid.UUID) (*RoadmapChangeList, error) {
	return s.closeChangeList(ctx, actorID, listID, func(tx pgx.Tx, l *RoadmapChangeList) error {
		if len(l.after) == 0 || l.UndoneAt != nil {
			return ErrChangesNotUndoable
		}
		for id, was := range l.after {
			now, _, err := taskStateTx(ctx, tx, uuid.MustParse(id))
			if errors.Is(err, ErrNotFound) || (err == nil && now != was) {
				return ErrChangeStale
			}
			if err != nil {
				return err
			}
		}
		run := changeRun{tx: tx, actorID: actorID, projectID: l.ProjectID, refs: map[string]uuid.UUID{}}
		for _, c := range l.Changes {
			if c.Made != nil && c.Ref != "" {
				run.refs[c.Ref] = *c.Made
			}
		}
		for i := len(l.Changes) - 1; i >= 0; i-- {
			if c := l.Changes[i]; c.Accepted {
				if err := run.undo(ctx, c); err != nil {
					return ChangeProblems{{i, err}}
				}
			}
		}
		if err := noteChangesTx(ctx, tx, actorID, l, "Undid"); err != nil {
			return err
		}
		_, err := tx.Exec(ctx, `UPDATE insideout.roadmap_change_lists SET undone_at = now() WHERE id = $1`, l.ID)
		return err
	})
}

// closeChangeList runs one step on the actor's list, with the list and the
// project's plan locked, and announces the change.
func (s *Store) closeChangeList(ctx context.Context, actorID, listID uuid.UUID, step func(tx pgx.Tx, l *RoadmapChangeList) error) (*RoadmapChangeList, error) {
	var out *RoadmapChangeList
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		l, err := readChangeListTx(ctx, tx, listID, " FOR UPDATE")
		if err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `SELECT pg_advisory_xact_lock(hashtext($1))`, l.ProjectID.String()); err != nil {
			return err
		}
		if err := step(tx, l); err != nil {
			return err
		}
		out, err = readChangeListTx(ctx, tx, listID, "")
		return err
	})
	if err != nil {
		return nil, err
	}
	s.noteRoadmapChange(out.ProjectID)
	return out, nil
}

// noteChangesTx puts a decision on the project's feed. It counts and does not
// name: everyone who opens the project reads the feed.
func noteChangesTx(ctx context.Context, tx pgx.Tx, actorID uuid.UUID, l *RoadmapChangeList, did string) error {
	n := 0
	for _, c := range l.Changes {
		if c.Accepted {
			n++
		}
	}
	_, err := tx.Exec(ctx, `INSERT INTO insideout.project_updates (project_id, author_id, kind, content) VALUES ($1, $2, 'note', $3)`,
		l.ProjectID, actorID, fmt.Sprintf("%s suggested roadmap changes: %d", did, n))
	return err
}

func readChangeListTx(ctx context.Context, tx pgx.Tx, id uuid.UUID, lock string) (*RoadmapChangeList, error) {
	lists, err := changeListsTx(ctx, tx, `id = $1`+lock, id)
	if err != nil {
		return nil, err
	}
	if len(lists) == 0 {
		return nil, ErrNotFound
	}
	return &lists[0], nil
}

func changeListsTx(ctx context.Context, tx pgx.Tx, where string, arg uuid.UUID) ([]RoadmapChangeList, error) {
	rows, err := tx.Query(ctx, `SELECT id, project_id, summary, changes, after, created_at, decided_at, undone_at
		FROM insideout.roadmap_change_lists WHERE `+where, arg)
	if err != nil {
		return nil, err
	}
	out, err := pgx.CollectRows(rows, func(row pgx.CollectableRow) (RoadmapChangeList, error) {
		l := RoadmapChangeList{Titles: map[string]string{}}
		err := row.Scan(&l.ID, &l.ProjectID, &l.Summary, &l.Changes, &l.after, &l.CreatedAt, &l.DecidedAt, &l.UndoneAt)
		return l, err
	})
	if err != nil {
		return nil, err
	}
	for i := range out {
		if err := titleChangesTx(ctx, tx, &out[i]); err != nil {
			return nil, err
		}
	}
	return out, nil
}

func titleChangesTx(ctx context.Context, tx pgx.Tx, l *RoadmapChangeList) error {
	var ids []uuid.UUID
	for _, c := range l.Changes {
		for _, v := range []string{c.TaskID, c.ParentID, c.OnID, c.Source.TaskID} {
			if id, err := uuid.Parse(v); err == nil {
				ids = append(ids, id)
			}
		}
	}
	rows, err := tx.Query(ctx, `SELECT id, title FROM insideout.roadmap_nodes WHERE id = ANY($1)`, ids)
	if err != nil {
		return err
	}
	var id uuid.UUID
	var title string
	_, err = pgx.ForEachRow(rows, []any{&id, &title}, func() error {
		l.Titles[id.String()] = title
		return nil
	})
	return err
}
