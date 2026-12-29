package store

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// ErrWorkspaceOwner refuses to demote or remove the workspace's owner, or to
// let them leave: they hand the workspace over first (TransferWorkspace), or
// delete it. The owner is always an admin, so a workspace always has one. It
// matches ErrConflict: handlers answer 409.
var ErrWorkspaceOwner = fmt.Errorf("%w: the workspace owner hands the workspace over first", ErrConflict)

type Membership struct {
	ID          uuid.UUID
	WorkspaceID uuid.UUID
	UserID      uuid.UUID
	Role        string
	CreatedAt   time.Time
	UpdatedAt   time.Time
}

type MemberWithUser struct {
	Membership
	Username string
	Email    string
	Owner    bool // of the workspace
	// Tasks they own in it, which lose their owner when they go: everyone's for
	// an admin, else the reader's own.
	Tasks int
}

// GetMembership is always called with userID as both the RLS actor and
// the row being looked up (checking "is userID a member") — self-
// referential against workspace_memberships_select's own EXISTS check,
// which is fine since a row is always visible to itself.
func (s *Store) GetMembership(ctx context.Context, workspaceID, userID uuid.UUID) (*Membership, error) {
	var m Membership
	err := s.withUserContext(ctx, userID, func(tx pgx.Tx) error {
		return tx.QueryRow(ctx, `
			SELECT id, workspace_id, user_id, role, created_at, updated_at
			FROM insideout.workspace_memberships WHERE workspace_id = $1 AND user_id = $2`,
			workspaceID, userID,
		).Scan(&m.ID, &m.WorkspaceID, &m.UserID, &m.Role, &m.CreatedAt, &m.UpdatedAt)
	})
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	return &m, nil
}

// ListMembers requires actorID to be a member, re-checked in the same
// transaction as the read: a non-member gets ErrForbidden, not an empty list
// that looks like a workspace with no members. RLS on workspace_memberships
// filters the same rows (20260819190000 restored the FORCE that 20260720153000
// had dropped), but a roster read shouldn't hinge on that table's RLS state —
// every other member-gated store call checks in Go too. The API still answers
// 404 up front via GetMembership.
func (s *Store) ListMembers(ctx context.Context, actorID, workspaceID uuid.UUID) ([]MemberWithUser, error) {
	var out []MemberWithUser
	err := s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if _, err := requireMember(ctx, tx, workspaceID, actorID); err != nil {
			return err
		}

		rows, err := tx.Query(ctx, `
			SELECT m.id, m.workspace_id, m.user_id, m.role, m.created_at, m.updated_at, u.username, u.email,
			       insideout._is_workspace_owner(m.workspace_id, m.user_id), COALESCE(o.tasks, 0)
			FROM insideout.workspace_memberships m
			JOIN insideout.users u ON u.id = m.user_id
			LEFT JOIN insideout._member_task_counts($1) o ON o.user_id = m.user_id
			WHERE m.workspace_id = $1
			ORDER BY m.created_at ASC`, workspaceID,
		)
		if err != nil {
			return err
		}
		defer rows.Close()

		for rows.Next() {
			var m MemberWithUser
			if err := rows.Scan(&m.ID, &m.WorkspaceID, &m.UserID, &m.Role, &m.CreatedAt, &m.UpdatedAt, &m.Username, &m.Email, &m.Owner, &m.Tasks); err != nil {
				return err
			}
			out = append(out, m)
		}
		return rows.Err()
	})
	if err != nil {
		return nil, err
	}
	return out, nil
}

// UpdateMemberRole requires actorID to be a workspace admin, re-checked in
// the same transaction as the write (TOCTOU-safe), and refuses
// (ErrWorkspaceOwner) to take the role away from the workspace's owner.
func (s *Store) UpdateMemberRole(ctx context.Context, actorID, workspaceID, targetUserID uuid.UUID, newRole string) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := lockWorkspaceAdmins(ctx, tx, workspaceID); err != nil {
			return err
		}
		if err := requireAdminMember(ctx, tx, workspaceID, actorID); err != nil {
			return err
		}
		owner, err := isWorkspaceOwner(ctx, tx, workspaceID, targetUserID)
		if err != nil {
			return err
		}
		if owner {
			if newRole == "admin" {
				return nil // as they are
			}
			return ErrWorkspaceOwner
		}

		tag, err := tx.Exec(ctx, `
			UPDATE insideout.workspace_memberships SET role = $3
			WHERE workspace_id = $1 AND user_id = $2`,
			workspaceID, targetUserID, newRole,
		)
		if err != nil {
			return err
		}
		if tag.RowsAffected() == 0 {
			return ErrNotFound
		}
		return nil
	})
}

// RemoveMember allows a workspace admin to remove anyone, or a member to
// remove themselves (self-leave), but not the workspace's owner
// (ErrWorkspaceOwner). Either way the workspace's join code, which the person
// knows, changes: the trigger on workspace_memberships does it and tells
// whoever was removed (20270106120000_membership_notices.sql).
func (s *Store) RemoveMember(ctx context.Context, actorID, workspaceID, targetUserID uuid.UUID) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := lockWorkspaceAdmins(ctx, tx, workspaceID); err != nil {
			return err
		}
		if actorID != targetUserID {
			if err := requireAdminMember(ctx, tx, workspaceID, actorID); err != nil {
				return err
			}
		}
		owner, err := isWorkspaceOwner(ctx, tx, workspaceID, targetUserID)
		if err != nil {
			return err
		}
		if owner {
			return ErrWorkspaceOwner
		}
		// Lock the user's bookmark namespace before clearing ownership (which
		// writes notices) so lock order matches guarded bookmark mutes.
		if err := lockUserBookmarksTx(ctx, tx, targetUserID); err != nil {
			return err
		}
		// Owning a node is write authority over its subtree, and authority needs
		// membership: a member who leaves stops owning the workspace's nodes
		// (rv5-TREEB-12). Before the delete, so a member leaving on their own
		// still passes the roadmap_nodes update policy. Each node gets a
		// 'cleared' history row and a node_handed_back feed row by the remover.
		if err := clearOwnershipTx(ctx, tx, actorID, workspaceID, targetUserID); err != nil {
			return err
		}

		// What pages were shared with them goes too: coming back is a new start.
		if _, err := tx.Exec(ctx, `DELETE FROM insideout.page_grants WHERE workspace_id = $1 AND user_id = $2`,
			workspaceID, targetUserID); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `SELECT insideout._clear_member_bookmarks($1, $2)`,
			workspaceID, targetUserID); err != nil {
			return err
		}

		tag, err := tx.Exec(ctx, `
			DELETE FROM insideout.workspace_memberships WHERE workspace_id = $1 AND user_id = $2`,
			workspaceID, targetUserID,
		)
		if err != nil {
			return err
		}
		if tag.RowsAffected() == 0 {
			return ErrNotFound
		}
		return nil
	})
}

// TransferWorkspace gives the workspace to another member, who becomes an
// admin; the old owner stays one. Only the owner may (ErrForbidden); a new
// owner who is no member is ErrNotFound.
func (s *Store) TransferWorkspace(ctx context.Context, actorID, workspaceID, toUserID uuid.UUID) error {
	return s.withUserContext(ctx, actorID, func(tx pgx.Tx) error {
		if err := lockWorkspaceAdmins(ctx, tx, workspaceID); err != nil {
			return err
		}
		if _, err := requireMember(ctx, tx, workspaceID, actorID); err != nil {
			return ErrNotFound
		}
		owner, err := isWorkspaceOwner(ctx, tx, workspaceID, actorID)
		if err != nil {
			return err
		}
		if !owner {
			return ErrForbidden
		}
		var moved bool
		err = tx.QueryRow(ctx, `SELECT insideout.transfer_workspace($1, $2)`, workspaceID, toUserID).Scan(&moved)
		if err == nil && !moved {
			return ErrNotFound
		}
		return err
	})
}

// lockWorkspaceAdmins serialises role changes, removals and hand-overs of one
// workspace for the rest of the transaction, so an admin cannot demote someone
// while the owner hands them the workspace. It is an advisory lock and not FOR
// UPDATE on the rows: row locks under FORCE RLS silently return zero rows when
// a policy calls another table (BUG-007), and the lock must come before the
// actor check so a loser re-reads who is still an admin.
func lockWorkspaceAdmins(ctx context.Context, tx pgx.Tx, workspaceID uuid.UUID) error {
	_, err := tx.Exec(ctx,
		`SELECT pg_advisory_xact_lock(hashtext('insideout.workspace_admins'), hashtext($1))`, workspaceID.String())
	return err
}

func isWorkspaceOwner(ctx context.Context, tx pgx.Tx, workspaceID, userID uuid.UUID) (bool, error) {
	var owner bool
	err := tx.QueryRow(ctx, `SELECT insideout._is_workspace_owner($1, $2)`, workspaceID, userID).Scan(&owner)
	return owner, err
}
