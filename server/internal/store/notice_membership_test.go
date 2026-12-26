package store

import (
	"context"
	"testing"

	"github.com/google/uuid"
)

// Whoever's place in a workspace changed reads it, outside the workspace too;
// what people did themselves is not told to them.
func TestAPersonHearsWhatHappenedToTheirPlaceInAWorkspace(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	owner, ana, ben := mkUser(t, st), mkUser(t, st), mkUser(t, st)
	ws, err := st.CreateWorkspace(ctx, owner.ID, "Shop", "")
	if err != nil {
		t.Fatal(err)
	}
	ok := func(what string, err error) {
		t.Helper()
		if err != nil {
			t.Fatalf("%s: %v", what, err)
		}
	}
	code := func() (c string) {
		t.Helper()
		w, err := st.GetWorkspaceForMember(ctx, ws.ID, owner.ID)
		ok("read the code", err)
		return w.Code
	}
	for _, u := range []*User{ana, ben} {
		_, err := st.JoinWorkspace(ctx, u.ID, ws.Code)
		ok("join", err)
	}
	// from checks the newest message to u: who did it, and where it leads.
	from := func(u, by *User, page uuid.UUID) {
		t.Helper()
		ns, _, err := st.ListNotices(ctx, u.ID)
		if err != nil || len(ns) == 0 {
			t.Fatalf("no message (%v)", err)
		}
		if n := ns[0]; n.SenderName != by.Username || n.Page != "workspace" || n.PageID != page {
			t.Errorf("%s from %q about %s %s, want from %q about workspace %s", n.Kind, n.SenderName, n.Page, n.PageID, by.Username, page)
		}
	}

	ok("promote", st.UpdateMemberRole(ctx, owner.ID, ws.ID, ana.ID, "admin"))
	wantInbox(t, st, ana, "promoted", "made_admin Shop")
	from(ana, owner, ws.ID)
	ok("the same role again", st.UpdateMemberRole(ctx, owner.ID, ws.ID, ana.ID, "admin"))
	ok("demote", st.UpdateMemberRole(ctx, owner.ID, ws.ID, ana.ID, "member"))
	wantInbox(t, st, ana, "demoted: the newest word only", "made_member Shop")

	old := code()
	ok("remove", st.RemoveMember(ctx, owner.ID, ws.ID, ana.ID))
	wantInbox(t, st, ana, "removed", "removed Shop")
	from(ana, owner, uuid.Nil)
	if code() == old {
		t.Error("the code is the same after a removal")
	}
	ns, _, _ := st.ListNotices(ctx, ana.ID)
	wantErr(t, "someone else reads it", st.ReadNotice(ctx, ben.ID, ns[0].ID), ErrNotFound)
	wantErr(t, "an outsider reads theirs", st.ReadNotice(ctx, ana.ID, ns[0].ID), nil)

	old = code()
	ok("leave", st.RemoveMember(ctx, ben.ID, ws.ID, ben.ID))
	wantInbox(t, st, ben, "left on their own")
	if code() == old {
		t.Error("the code is the same after somebody left")
	}
	_, err = st.JoinWorkspace(ctx, ben.ID, old)
	wantErr(t, "back in with the old code", err, ErrNotFound)

	_, err = st.JoinWorkspace(ctx, ben.ID, code())
	ok("join again", err)
	ok("hand over", st.TransferWorkspace(ctx, owner.ID, ws.ID, ben.ID))
	wantInbox(t, st, ben, "handed the workspace, said once", "workspace_given Shop")
	from(ben, owner, ws.ID)
	wantInbox(t, st, owner, "handed it over")

	ok("delete", st.DeleteWorkspace(ctx, ben.ID, ws.ID))
	wantInbox(t, st, owner, "the workspace deleted", "workspace_deleted Shop")
	from(owner, ben, uuid.Nil)
	wantInbox(t, st, ben, "deleted it")
	wantInbox(t, st, ana, "outside already", "removed Shop read")
}

// An owner who deletes their account leaves the workspace to somebody, who
// hears it, without the old name; the code changes then too.
func TestAnErasedOwnersWorkspaceIsAnnounced(t *testing.T) {
	st := newTestStore(t)
	ctx := context.Background()
	owner, ana := mkUser(t, st), mkUser(t, st)
	ws, err := st.CreateWorkspace(ctx, owner.ID, "Shop", "")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.JoinWorkspace(ctx, ana.ID, ws.Code); err != nil {
		t.Fatal(err)
	}
	if err := st.EraseUser(ctx, owner.ID); err != nil {
		t.Fatal(err)
	}
	ns, _, err := st.ListNotices(ctx, ana.ID)
	if err != nil || len(ns) != 1 || ns[0].Kind != "workspace_given" || ns[0].SenderName != "" {
		t.Fatalf("messages = %+v (%v), want workspace_given from nobody by name", ns, err)
	}
	if w, err := st.GetWorkspaceForMember(ctx, ws.ID, ana.ID); err != nil || w.Code == ws.Code {
		t.Errorf("the code is the same after its owner deleted their account (%v)", err)
	}
}
