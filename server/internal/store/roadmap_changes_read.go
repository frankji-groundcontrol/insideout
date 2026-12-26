package store

import (
	"context"
	"encoding/json"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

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
		l := RoadmapChangeList{Titles: map[string]string{}, People: map[string]string{}}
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
	var tasks, people []uuid.UUID
	for _, c := range l.Changes {
		for _, v := range []string{c.TaskID, c.ParentID, c.OnID, c.Source.TaskID} {
			if id, err := uuid.Parse(v); err == nil {
				tasks = append(tasks, id)
			}
		}
		if c.OwnerID != nil {
			if id, err := uuid.Parse(*c.OwnerID); err == nil {
				people = append(people, id)
			}
		}
		// A task the list removed is named by what it was.
		var was struct{ Row struct{ Title string } }
		if c.Action == "remove" && json.Unmarshal(c.Before, &was) == nil {
			l.Titles[c.TaskID] = was.Row.Title
		}
	}
	if err := namesTx(ctx, tx, `SELECT id, title FROM insideout.roadmap_nodes WHERE id = ANY($1)`, tasks, l.Titles); err != nil {
		return err
	}
	return namesTx(ctx, tx, `SELECT id, username FROM insideout.users WHERE id = ANY($1)`, people, l.People)
}

func namesTx(ctx context.Context, tx pgx.Tx, query string, ids []uuid.UUID, into map[string]string) error {
	rows, err := tx.Query(ctx, query, ids)
	if err != nil {
		return err
	}
	var id uuid.UUID
	var name string
	_, err = pgx.ForEachRow(rows, []any{&id, &name}, func() error {
		into[id.String()] = name
		return nil
	})
	return err
}
