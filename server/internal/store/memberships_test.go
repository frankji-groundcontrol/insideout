package store

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/google/uuid"
)

// ListMembers is member-only. A member sees the roster (join order); a
// non-member — a stranger, or someone who has since left — gets ErrForbidden,
// never an empty list that reads as "this workspace has no members".
func TestListMembers_MemberOnly(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()

	admin := mkUser(t, st)
	member := mkUser(t, st)
	stranger := mkUser(t, st)

	ws, err := st.CreateWorkspace(ctx, admin.ID, "Roster WS", "")
	if err != nil {
		t.Fatalf("create workspace: %v", err)
	}
	if _, err := st.JoinWorkspace(ctx, member.ID, ws.Code); err != nil {
		t.Fatalf("join workspace: %v", err)
	}

	for _, viewer := range []*User{admin, member} {
		list, err := st.ListMembers(ctx, viewer.ID, ws.ID)
		if err != nil {
			t.Fatalf("member ListMembers: %v", err)
		}
		if len(list) != 2 {
			t.Fatalf("roster has %d rows, want 2", len(list))
		}
		if list[0].UserID != admin.ID || list[0].Role != "admin" {
			t.Fatalf("roster[0] = %s/%s, want the admin first (join order)", list[0].UserID, list[0].Role)
		}
		if list[1].UserID != member.ID || list[1].Role != "member" {
			t.Fatalf("roster[1] = %s/%s, want the member second", list[1].UserID, list[1].Role)
		}
	}

	list, err := st.ListMembers(ctx, stranger.ID, ws.ID)
	if !errors.Is(err, ErrForbidden) {
		t.Fatalf("stranger ListMembers: want ErrForbidden, got err=%v with %d rows", err, len(list))
	}
	if list != nil {
		t.Fatalf("stranger ListMembers returned %d rows alongside the error, want none", len(list))
	}

	// Leaving revokes the roster too.
	if err := st.RemoveMember(ctx, member.ID, ws.ID, member.ID); err != nil {
		t.Fatalf("member leaves: %v", err)
	}
	if _, err := st.ListMembers(ctx, member.ID, ws.ID); !errors.Is(err, ErrForbidden) {
		t.Fatalf("former member ListMembers: want ErrForbidden, got %v", err)
	}
}

// rv4-FR-F134, F141, F146: a workspace needs at least one admin, or it can
// never be administered again. Its owner is that admin: they can neither step
// down, leave nor be removed before they hand the workspace over.

// rvStoreDbAdmins counts the admins of a workspace as viewer, who has to be a
// member, sees the roster.
func rvStoreDbAdmins(t *testing.T, st *Store, viewer, workspace uuid.UUID) int {
	t.Helper()
	list, err := st.ListMembers(context.Background(), viewer, workspace)
	if err != nil {
		t.Fatalf("roster: %v", err)
	}
	n := 0
	for _, m := range list {
		if m.Role == "admin" {
			n++
		}
	}
	return n
}

func TestWorkspaceOwnerStaysUntilTheyHandItOver(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	a, b, c := mkUser(t, st), mkUser(t, st), mkUser(t, st)
	ws, err := st.CreateWorkspace(ctx, a.ID, "Hand over", "")
	if err != nil {
		t.Fatalf("create workspace: %v", err)
	}
	for _, u := range []*User{b, c} {
		if _, err := st.JoinWorkspace(ctx, u.ID, ws.Code); err != nil {
			t.Fatalf("join: %v", err)
		}
	}
	want := func(what string, err, target error) {
		t.Helper()
		if !errors.Is(err, target) || (target == nil && err != nil) {
			t.Errorf("%s: want %v, got %v", what, target, err)
		}
	}
	want("promote b", st.UpdateMemberRole(ctx, a.ID, ws.ID, b.ID, "admin"), nil)
	// A second admin changes nothing for the owner.
	want("the owner stepping down", st.UpdateMemberRole(ctx, a.ID, ws.ID, a.ID, "member"), ErrWorkspaceOwner)
	want("the owner leaving", st.RemoveMember(ctx, a.ID, ws.ID, a.ID), ErrWorkspaceOwner)
	want("an admin demoting the owner", st.UpdateMemberRole(ctx, b.ID, ws.ID, a.ID, "member"), ErrWorkspaceOwner)
	want("an admin removing the owner", st.RemoveMember(ctx, b.ID, ws.ID, a.ID), ErrWorkspaceOwner)
	want("writing admin over the owner's admin", st.UpdateMemberRole(ctx, a.ID, ws.ID, a.ID, "admin"), nil)
	// The database refuses on its own.
	for _, q := range []string{`UPDATE insideout.workspace_memberships SET role = 'member' WHERE workspace_id = $1 AND user_id = $2`,
		`DELETE FROM insideout.workspace_memberships WHERE workspace_id = $1 AND user_id = $2`} {
		if tag, err := asApp(t, st, b.ID, "", q, ws.ID, a.ID); err != nil || tag.RowsAffected() != 0 {
			t.Errorf("%s as an admin: %d rows, err %v, want 0 rows", q, tag.RowsAffected(), err)
		}
	}

	outsider := mkUser(t, st)
	want("an admin handing it over", st.TransferWorkspace(ctx, b.ID, ws.ID, b.ID), ErrForbidden)
	want("an outsider handing it over", st.TransferWorkspace(ctx, outsider.ID, ws.ID, outsider.ID), ErrNotFound)
	want("handing it to an outsider", st.TransferWorkspace(ctx, a.ID, ws.ID, outsider.ID), ErrNotFound)
	want("handing it to a plain member", st.TransferWorkspace(ctx, a.ID, ws.ID, c.ID), nil)
	if n := rvStoreDbAdmins(t, st, c.ID, ws.ID); n != 3 {
		t.Errorf("%d admins after the hand-over, want a, b and c", n)
	}
	want("the old owner leaving", st.RemoveMember(ctx, a.ID, ws.ID, a.ID), nil)
	want("the new owner leaving", st.RemoveMember(ctx, c.ID, ws.ID, c.ID), ErrWorkspaceOwner)
}

// An admin demoting b while the owner hands b the workspace must not leave a
// workspace whose owner is no admin. The owner-side transaction holds b's row
// so the hand-over is in flight while the demotion starts.
func TestHandOverAndDemotionDoNotCross(t *testing.T) {
	st := newTestStore(t)
	owner := rvStoreDbOwnerStore(t)
	ctx := context.Background()
	a, b, c := mkUser(t, st), mkUser(t, st), mkUser(t, st)
	ws, err := st.CreateWorkspace(ctx, a.ID, "Hand over, race", "")
	if err != nil {
		t.Fatalf("create workspace: %v", err)
	}
	for _, u := range []*User{b, c} {
		if _, err := st.JoinWorkspace(ctx, u.ID, ws.Code); err != nil {
			t.Fatalf("join: %v", err)
		}
		if err := st.UpdateMemberRole(ctx, a.ID, ws.ID, u.ID, "admin"); err != nil {
			t.Fatalf("promote: %v", err)
		}
	}

	hold, err := owner.Pool.Begin(ctx)
	if err != nil {
		t.Fatalf("begin the holding transaction: %v", err)
	}
	defer hold.Rollback(ctx)
	var xid string
	if err := hold.QueryRow(ctx, `UPDATE insideout.workspace_memberships SET role = role WHERE workspace_id = $1 AND user_id = $2 RETURNING (txid_current() % 4294967296)::text`, ws.ID, b.ID).Scan(&xid); err != nil {
		t.Fatalf("hold b's row: %v", err)
	}

	type outcome struct {
		who string
		err error
	}
	done := make(chan outcome, 2)
	go func() { done <- outcome{"a hands over to b", st.TransferWorkspace(ctx, a.ID, ws.ID, b.ID)} }()
	deadline := time.Now().Add(5 * time.Second)
	for {
		var waiting int
		if err := owner.Pool.QueryRow(ctx, `SELECT count(*) FROM pg_locks WHERE locktype = 'transactionid' AND NOT granted AND transactionid::text = $1`, xid).Scan(&waiting); err != nil {
			t.Fatalf("look for the waiting update: %v", err)
		}
		if waiting > 0 {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("the hand-over never reached its UPDATE")
		}
		time.Sleep(10 * time.Millisecond)
	}
	go func() { done <- outcome{"c demotes b", st.UpdateMemberRole(ctx, c.ID, ws.ID, b.ID, "member")} }()
	time.Sleep(300 * time.Millisecond) // unserialised: c's call has read who the owner is; serialised: it is queued behind a's
	if err := hold.Rollback(ctx); err != nil {
		t.Fatalf("release b's row: %v", err)
	}

	var results []outcome
	for i := 0; i < 2; i++ {
		select {
		case o := <-done:
			results = append(results, o)
		case <-time.After(10 * time.Second):
			t.Fatalf("a call never returned; got %v", results)
		}
	}
	var admins int
	if err := owner.Pool.QueryRow(ctx, `SELECT count(*) FROM insideout.workspace_memberships WHERE workspace_id = $1 AND user_id = $2 AND role = 'admin'`, ws.ID, b.ID).Scan(&admins); err != nil {
		t.Fatalf("read b's role: %v", err)
	}
	if admins != 1 {
		t.Errorf("the new owner is no admin (%+v)", results)
	}
}
