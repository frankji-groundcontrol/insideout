package store

import (
	"context"
	"errors"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// The store's authorization predicates (rv5-STRS-05). Each runs inside the
// caller's transaction, so the check and the write it guards see one state.

// requireAdminMember allows a current admin of the workspace.
func requireAdminMember(ctx context.Context, tx pgx.Tx, workspaceID, actorID uuid.UUID) error {
	var role string
	err := tx.QueryRow(ctx, `
		SELECT role FROM insideout.workspace_memberships
		WHERE workspace_id = $1 AND user_id = $2`,
		workspaceID, actorID,
	).Scan(&role)
	if errors.Is(err, pgx.ErrNoRows) {
		return ErrForbidden
	}
	if err != nil {
		return err
	}
	if role != "admin" {
		return ErrForbidden
	}
	return nil
}

// requireMember is used by domain packages (projects, ideas, prds) that
// need "must currently be a member" re-checked inside their own write
// transactions.
func requireMember(ctx context.Context, tx pgx.Tx, workspaceID, userID uuid.UUID) (role string, err error) {
	// No FOR KEY SHARE: with FORCE RLS on a table whose policy calls
	// _is_member, row locks silently return zero rows (BUG-007). The
	// check and the write still share this transaction.
	err = tx.QueryRow(ctx, `
		SELECT role FROM insideout.workspace_memberships
		WHERE workspace_id = $1 AND user_id = $2`,
		workspaceID, userID,
	).Scan(&role)
	if errors.Is(err, pgx.ErrNoRows) {
		return "", ErrForbidden
	}
	return role, err
}

// requirePlanWriter allows the project owner or a workspace admin to
// change the plan, and the project row itself (repo link, sync cursor):
// the level the projects_update RLS policy requires. A plain member can read it and leave notes, but
// not add, edit, move, or delete roadmap nodes, and not file a
// proposal (BUG-020).
func requirePlanWriter(ctx context.Context, tx pgx.Tx, projectID, userID uuid.UUID) error {
	var workspaceID uuid.UUID
	var ownerID *uuid.UUID
	err := tx.QueryRow(ctx,
		`SELECT workspace_id, owner_id FROM insideout.projects WHERE id = $1`, projectID,
	).Scan(&workspaceID, &ownerID)
	if errors.Is(err, pgx.ErrNoRows) {
		return ErrNotFound
	}
	if err != nil {
		return err
	}
	if ownerID != nil && *ownerID == userID {
		return nil
	}
	role, err := requireMember(ctx, tx, workspaceID, userID)
	if err != nil {
		return err
	}
	if role != "admin" {
		return ErrForbidden
	}
	return nil
}

// Access is a person's level on a page: a project, a PRD or a roadmap task.
// The database computes it (insideout._page_level, 20261228100000), and the
// read policies ask the same rule.
type Access int

const (
	AccessNone Access = iota
	AccessView
	AccessEdit
	AccessManage
)

func (a Access) String() string { return [...]string{"none", "view", "edit", "manage"}[a] }

// PageKind names the three kinds of page as the database does.
type PageKind string

const (
	PageProject PageKind = "project"
	PagePrd     PageKind = "prd"
	PageTask    PageKind = "task"
)

func pageLevel(ctx context.Context, tx pgx.Tx, kind PageKind, id, userID uuid.UUID) (Access, error) {
	var a Access
	err := tx.QueryRow(ctx, `SELECT insideout._page_level($1, $2, $3)`, kind, id, userID).Scan(&a)
	return a, err
}

// requirePage allows userID at the given level or above. A page they cannot
// open answers ErrNotFound: its existence is not disclosed.
func requirePage(ctx context.Context, tx pgx.Tx, kind PageKind, id, userID uuid.UUID, need Access) error {
	has, err := pageLevel(ctx, tx, kind, id, userID)
	switch {
	case err != nil:
		return err
	case has == AccessNone:
		return ErrNotFound
	case has < need:
		return ErrForbidden
	}
	return nil
}

// requireNodeWriter allows a write to one roadmap node: Edit on it.
func requireNodeWriter(ctx context.Context, tx pgx.Tx, nodeID, userID uuid.UUID) error {
	return requirePage(ctx, tx, PageTask, nodeID, userID, AccessEdit)
}

// requireWriterUnder allows a new task under parentID (nil: a root): Edit
// there that reaches the pages below it.
func requireWriterUnder(ctx context.Context, tx pgx.Tx, projectID uuid.UUID, parentID *uuid.UUID, userID uuid.UUID) error {
	kind, id := PageProject, projectID
	if parentID != nil {
		kind, id = PageTask, *parentID
	}
	if err := requirePage(ctx, tx, kind, id, userID, AccessEdit); err != nil {
		return err
	}
	var ok bool
	err := tx.QueryRow(ctx, `SELECT insideout._can_write_under($1, $2, $3)`, projectID, parentID, userID).Scan(&ok)
	if err == nil && !ok {
		return ErrForbidden
	}
	return err
}

// requireNodeManager allows moving, deleting or reassigning a node: Edit on it
// and on what it hangs from. A delegate therefore manages what lies strictly
// below the node they were handed, never that node itself (owner decision 3,
// 2026-11-21).
func requireNodeManager(ctx context.Context, tx pgx.Tx, nodeID, userID uuid.UUID) error {
	if err := requireNodeWriter(ctx, tx, nodeID, userID); err != nil {
		return err
	}
	var above uuid.UUID
	var kind PageKind
	if err := tx.QueryRow(ctx, `
		SELECT COALESCE(parent_id, project_id), CASE WHEN parent_id IS NULL THEN 'project' ELSE 'task' END
		FROM insideout.roadmap_nodes WHERE id = $1`, nodeID).Scan(&above, &kind); err != nil {
		return err
	}
	err := requirePage(ctx, tx, kind, above, userID, AccessEdit)
	if errors.Is(err, ErrNotFound) {
		return ErrForbidden // they see the node, not what it hangs from
	}
	return err
}

// requireNodeSharer allows a change of who can open a node: a new person in
// charge, or a new parent to follow. Where everyone in the workspace can open
// it anyway the caller's Edit will do; a restricted one takes Manage.
func requireNodeSharer(ctx context.Context, tx pgx.Tx, nodeID, userID uuid.UUID) error {
	var ok bool
	err := tx.QueryRow(ctx, `SELECT insideout._page_open('task', $1) OR insideout._page_level('task', $1, $2) = 3`,
		nodeID, userID).Scan(&ok)
	if err == nil && !ok {
		return ErrForbidden
	}
	return err
}
