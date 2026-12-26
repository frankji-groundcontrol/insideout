package store

import (
	"context"
	"fmt"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// Deleting a PRD and moving it to another project. Both belong to its author
// and to the workspace's managers.

// ErrPrdPlace: a PRD moves only within its workspace.
var ErrPrdPlace = fmt.Errorf("%w: a PRD moves to a project of its own workspace", ErrValidation)

// PrdContents is what a delete takes along; the Tasks stay and lose their link.
type PrdContents struct{ Chats, Revisions, Commits, Tasks int }

// requirePrdKeeper returns a PRD the actor wrote, or whose workspace they manage.
func requirePrdKeeper(ctx context.Context, tx pgx.Tx, prdID, actorID uuid.UUID) (*Prd, error) {
	prd, err := scanPrd(tx.QueryRow(ctx, `SELECT `+prdColumns+` FROM insideout.prds WHERE id = $1`, prdID))
	if err != nil {
		return nil, err
	}
	role, err := requireMember(ctx, tx, prd.WorkspaceID, actorID)
	if err == nil && role != "admin" && prd.AuthorID != actorID {
		err = ErrForbidden
	}
	return prd, err
}

// ReadPrdContents counts what DeletePrd would take, other people's chats and
// hidden tasks too.
func (s *Store) ReadPrdContents(ctx context.Context, actorID, prdID uuid.UUID) (*PrdContents, error) {
	var c PrdContents
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if _, err := requirePrdKeeper(ctx, tx, prdID, actorID); err != nil {
			return err
		}
		return tx.QueryRow(ctx, `SELECT chats, revisions, commits, tasks FROM insideout._prd_contents($1)`, prdID).
			Scan(&c.Chats, &c.Revisions, &c.Commits, &c.Tasks)
	})
	if err != nil {
		return nil, err
	}
	return &c, nil
}

// DeletePrd takes the PRD with its chats, revisions and commits. Tasks stay
// without their link, and the idea it came from can be converted again.
func (s *Store) DeletePrd(ctx context.Context, actorID, prdID uuid.UUID) error {
	var projects []uuid.UUID
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if _, err := requirePrdKeeper(ctx, tx, prdID, actorID); err != nil {
			return err
		}
		rows, err := tx.Query(ctx, `SELECT DISTINCT project_id FROM insideout.roadmap_nodes WHERE prd_id = $1`, prdID)
		if err != nil {
			return err
		}
		if projects, err = pgx.CollectRows(rows, pgx.RowTo[uuid.UUID]); err != nil {
			return err
		}
		_, err = tx.Exec(ctx, `DELETE FROM insideout.prds WHERE id = $1`, prdID)
		return err
	})
	if err == nil {
		for _, id := range projects {
			s.noteRoadmapChange(id) // open roadmaps drop the link
		}
	}
	return err
}

// MovePrd puts the PRD into a project of the same workspace, or into none
// (nil). It takes Edit on the target, as adding a page there does. A PRD that a
// hidden project kept from the workspace stays closed: it stops following, and
// names the people who could open it. Tasks keep their link to it, in whichever
// project they are: a task may come from any PRD of the workspace.
func (s *Store) MovePrd(ctx context.Context, actorID, prdID uuid.UUID, projectID *uuid.UUID) (*Prd, error) {
	var moved *Prd
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		prd, err := requirePrdKeeper(ctx, tx, prdID, actorID)
		if err != nil {
			return err
		}
		if projectID != nil {
			if err := requireWriterUnder(ctx, tx, *projectID, nil, actorID); err != nil {
				return err
			}
			var workspaceID uuid.UUID
			if err := tx.QueryRow(ctx, `SELECT workspace_id FROM insideout.projects WHERE id = $1`, *projectID).Scan(&workspaceID); err != nil {
				return err
			}
			if workspaceID != prd.WorkspaceID {
				return ErrPrdPlace
			}
		}
		same := prd.ProjectID == projectID || (prd.ProjectID != nil && projectID != nil && *prd.ProjectID == *projectID)
		if !same {
			var open bool
			if err := tx.QueryRow(ctx, `SELECT insideout._page_open('prd', $1)`, prdID).Scan(&open); err != nil {
				return err
			}
			restrict := prd.Restricted || !open
			if restrict && !prd.Restricted {
				if err := nameFollowers(ctx, tx, actorID, prd.WorkspaceID, PagePrd, prdID); err != nil {
					return err
				}
			}
			if prd, err = scanPrd(tx.QueryRow(ctx, `
				UPDATE insideout.prds SET project_id = $2, restricted = $3 WHERE id = $1 RETURNING `+prdColumns,
				prdID, projectID, restrict)); err != nil {
				return err
			}
		}
		moved = prd
		moved.Access, err = pageLevel(ctx, tx, PagePrd, prdID, actorID)
		return err
	})
	if err != nil {
		return nil, err
	}
	return moved, nil
}
