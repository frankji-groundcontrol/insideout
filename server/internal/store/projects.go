package store

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

type Project struct {
	ID          uuid.UUID
	WorkspaceID uuid.UUID
	Title       string
	Description string
	OwnerID     *uuid.UUID
	CreatedBy   uuid.UUID
	Status      string
	RepoURL     string
	CreatedAt   time.Time
	UpdatedAt   time.Time
	// CanWritePlan: the reading actor is a plan writer of the project
	// (insideout._is_plan_writer: its owner while a member, or a workspace
	// admin), the right a root node or a rebuild needs. Reads compute it.
	CanWritePlan bool
	// PrdID is the PRD the project was built from, nil for a project made
	// by hand (rv5-PARB-03). Reads compute it.
	PrdID *uuid.UUID
	// Restricted: only named people open the project, not the whole workspace.
	Restricted bool
	// Access is the reading actor's level. AccessNone is someone who holds a
	// task or PRD inside: they get the project's name and nothing else of it.
	Access Access
}

// ProjectWithLatest is a project annotated with its most recent update (if
// any) — the board view's core data shape.
type ProjectWithLatest struct {
	Project
	LatestUpdateKind    *string
	LatestUpdateContent *string
	LatestUpdateAt      *time.Time
	LatestUpdateAuthor  *string
}

const projectColumns = `id, workspace_id, title, description, owner_id, created_by, status, repo_url, created_at, updated_at, restricted`

func scanProject(row pgx.Row) (*Project, error) {
	var p Project
	err := row.Scan(&p.ID, &p.WorkspaceID, &p.Title, &p.Description, &p.OwnerID, &p.CreatedBy, &p.Status, &p.RepoURL, &p.CreatedAt, &p.UpdatedAt, &p.Restricted)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, ErrNotFound
	}
	return &p, err
}

// prdOfProject is the PRD a project was built from, as a column expression
// over the project alias p (PrdIDForProject's rule).
const prdOfProject = `(SELECT id FROM insideout.prds WHERE project_id = p.id ORDER BY created_at DESC LIMIT 1)`

// markViewerFields computes the read-only fields of p inside the caller's
// transaction: CanWritePlan, from the same SQL rule the roadmap policies use,
// PrdID and Access.
func markViewerFields(ctx context.Context, tx pgx.Tx, p *Project, actorID uuid.UUID) error {
	err := tx.QueryRow(ctx, `SELECT insideout._is_plan_writer(p.id, $2), `+prdOfProject+`, insideout._page_level('project', p.id, $2)
		FROM (SELECT $1::uuid AS id) p`, p.ID, actorID).Scan(&p.CanWritePlan, &p.PrdID, &p.Access)
	p.withhold()
	return err
}

// withhold leaves a reader without access the project's name and dates.
func (p *Project) withhold() {
	if p.Access == AccessNone {
		p.Description, p.Status, p.RepoURL, p.OwnerID = "", "", "", nil
	}
}

// CreateProject requires actorID to currently be a workspace member,
// re-checked in the same transaction as the insert. Owner defaults to the
// creator.
func (s *Store) CreateProject(ctx context.Context, actorID, workspaceID uuid.UUID, title, description string) (*Project, error) {
	var p *Project
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if _, err := requireMember(ctx, tx, workspaceID, actorID); err != nil {
			return err
		}
		row := tx.QueryRow(ctx, `
			INSERT INTO insideout.projects (workspace_id, title, description, owner_id, created_by)
			VALUES ($1, $2, $3, $4, $4)
			RETURNING `+projectColumns,
			workspaceID, title, description, actorID,
		)
		var scanErr error
		if p, scanErr = scanProject(row); scanErr != nil {
			return scanErr
		}
		return markViewerFields(ctx, tx, p, actorID)
	})
	if err != nil {
		return nil, err
	}
	return p, nil
}

// ListProjectsForWorkspace requires actorID to be a member, re-checked in the
// same transaction as the read (ARCH-08, like ListMembers): a non-member gets
// ErrForbidden, not an empty board. The API still answers 404 up front via
// GetMembership.
func (s *Store) ListProjectsForWorkspace(ctx context.Context, actorID, workspaceID uuid.UUID) ([]ProjectWithLatest, error) {
	var out []ProjectWithLatest
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if _, err := requireMember(ctx, tx, workspaceID, actorID); err != nil {
			return err
		}

		rows, err := tx.Query(ctx, `
			SELECT `+qualifyColumns("p", projectColumns)+`,
			       lu.kind, lu.content, lu.created_at, lu.author, insideout._is_plan_writer(p.id, $2), `+prdOfProject+`,
			       insideout._project_level(p.id, p.workspace_id, p.owner_id, p.restricted, $2)
			FROM insideout.projects p
			LEFT JOIN LATERAL (
				SELECT kind, content, created_at, `+authorName+` AS author
				FROM insideout.project_updates
				WHERE project_id = p.id
				ORDER BY created_at DESC
				LIMIT 1
			) lu ON true
			WHERE p.workspace_id = $1
			ORDER BY COALESCE(lu.created_at, p.created_at) DESC`,
			workspaceID, actorID,
		)
		if err != nil {
			return err
		}
		defer rows.Close()

		for rows.Next() {
			var pw ProjectWithLatest
			if err := rows.Scan(&pw.ID, &pw.WorkspaceID, &pw.Title, &pw.Description, &pw.OwnerID, &pw.CreatedBy, &pw.Status, &pw.RepoURL, &pw.CreatedAt, &pw.UpdatedAt, &pw.Restricted,
				&pw.LatestUpdateKind, &pw.LatestUpdateContent, &pw.LatestUpdateAt, &pw.LatestUpdateAuthor, &pw.CanWritePlan, &pw.PrdID, &pw.Access); err != nil {
				return err
			}
			pw.withhold()
			out = append(out, pw)
		}
		return rows.Err()
	})
	if err != nil {
		return nil, err
	}
	return out, nil
}

// GetProjectForMember returns the project only if viewerID may know of it:
// AccessNone means its name alone.
func (s *Store) GetProjectForMember(ctx context.Context, projectID, viewerID uuid.UUID) (*Project, error) {
	var p *Project
	err := s.withUserContext(ctx, viewerID, func(tx pgx.Tx) error {
		row := tx.QueryRow(ctx, `
			SELECT `+qualifyColumns("p", projectColumns)+`
			FROM insideout.projects p
			JOIN insideout.workspace_memberships m ON m.workspace_id = p.workspace_id AND m.user_id = $2
			WHERE p.id = $1`,
			projectID, viewerID,
		)
		var scanErr error
		if p, scanErr = scanProject(row); scanErr != nil {
			return scanErr
		}
		return markViewerFields(ctx, tx, p, viewerID)
	})
	if err != nil {
		return nil, err
	}
	return p, nil
}

type ProjectUpdateFields struct {
	Title       string
	Description string
	Status      string
	// OwnerID sets the owner when non-nil. ClearOwner removes the owner
	// (a PATCH ownerId of null or ""). Neither keeps the current owner,
	// which is what a PATCH that omits ownerId asks for. Both set is
	// ErrValidation, and only after the caller is allowed to edit.
	OwnerID    *uuid.UUID
	ClearOwner bool
}

// ErrHandoverNeedsAdmin is the ErrForbidden a project's editor gets for one thing
// only: asking to give the project to someone else, or to nobody, without being
// a workspace admin. errors.Is(err, ErrForbidden) holds for it too.
var ErrHandoverNeedsAdmin = fmt.Errorf("%w: giving a project to someone else needs a workspace admin", ErrForbidden)

// UpdateProject takes Edit on the project. Changing the owner is narrower:
// someone who is not a workspace admin may edit the project but not give it
// away, and gets ErrHandoverNeedsAdmin before the UPDATE is tried.
// Omitting the owner (OwnerID nil, ClearOwner false) keeps the current one,
// so that edit stays an edit. ClearOwner, or a different OwnerID, is
// a hand-over. A new owner who is not a member of the workspace is
// ErrValidation. No explicit row lock (FOR UPDATE) — see the comment on
// requireCreatorOrAdmin in workspaces.go for why: this table's SELECT policy
// references workspace_memberships, which Postgres cannot correctly
// re-evaluate under EvalPlanQual row-locking.
func (s *Store) UpdateProject(ctx context.Context, actorID, projectID uuid.UUID, f ProjectUpdateFields) (*Project, error) {
	var p *Project
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		var workspaceID uuid.UUID
		var ownerID *uuid.UUID
		err := tx.QueryRow(ctx, `SELECT workspace_id, owner_id FROM insideout.projects WHERE id = $1`, projectID).
			Scan(&workspaceID, &ownerID)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return err
		}

		// Edit does for a change that keeps the owner, including one that leaves
		// the owner out. Any hand-over needs an admin.
		if err := requirePage(ctx, tx, PageProject, projectID, actorID, AccessEdit); err != nil {
			return err
		}
		omitted := !f.ClearOwner && f.OwnerID == nil
		sameOwner := !f.ClearOwner && f.OwnerID != nil && ownerID != nil && *f.OwnerID == *ownerID
		keepsOwner := omitted || sameOwner
		if !keepsOwner {
			err := requireAdminMember(ctx, tx, workspaceID, actorID)
			if errors.Is(err, ErrForbidden) {
				return ErrHandoverNeedsAdmin
			}
			if err != nil {
				return err
			}
		}

		// Whom the project is given to has to be a member of its workspace, as a
		// roadmap node's owner does. Judged after the caller's standing, so a
		// caller who may not change the owner learns nothing about who is in
		// the workspace; and only for a change, so a project whose owner has
		// since left stays editable with the owner the client was shown.
		if f.ClearOwner && f.OwnerID != nil {
			return ErrValidation
		}
		if f.OwnerID != nil && !keepsOwner {
			_, err := requireMember(ctx, tx, workspaceID, *f.OwnerID)
			if errors.Is(err, ErrForbidden) {
				return ErrValidation
			}
			if err != nil {
				return err
			}
		}

		// Resolve the column before the UPDATE. An omission writes the owner
		// the row already has, so the policy sees no change of owner; a clear
		// writes NULL.
		write := f
		if f.ClearOwner {
			write.OwnerID = nil
		} else if f.OwnerID == nil {
			write.OwnerID = ownerID
		}
		var upErr error
		if p, upErr = updateProjectRow(ctx, tx, projectID, write); upErr != nil {
			return upErr
		}
		return markViewerFields(ctx, tx, p, actorID)
	})
	if err != nil {
		return nil, err
	}
	return p, nil
}

// updateProjectRow is the one UPDATE of a project's editable fields. Who may
// call it is decided by UpdateProject before it gets here. The database refuses
// a caller whose standing changed since (42501): that is ErrForbidden.
func updateProjectRow(ctx context.Context, tx pgx.Tx, projectID uuid.UUID, f ProjectUpdateFields) (*Project, error) {
	p, err := scanProject(tx.QueryRow(ctx, `
		UPDATE insideout.projects
		SET title = $2, description = $3, status = $4, owner_id = $5
		WHERE id = $1
		RETURNING `+projectColumns,
		projectID, f.Title, f.Description, f.Status, f.OwnerID,
	))
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) && pgErr.Code == "42501" {
		return nil, ErrForbidden
	}
	return p, err
}

// DeleteProject requires actorID to be a workspace admin.
func (s *Store) DeleteProject(ctx context.Context, actorID, projectID uuid.UUID) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		var workspaceID uuid.UUID
		err := tx.QueryRow(ctx, `SELECT workspace_id FROM insideout.projects WHERE id = $1`, projectID).Scan(&workspaceID)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return err
		}

		role, err := requireMember(ctx, tx, workspaceID, actorID)
		if err != nil {
			return err
		}
		if role != "admin" {
			return ErrForbidden
		}

		_, err = tx.Exec(ctx, `DELETE FROM insideout.projects WHERE id = $1`, projectID)
		return err
	})
}
