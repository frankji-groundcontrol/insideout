package store

import (
	"context"
	"testing"

	"github.com/google/uuid"
)

// prd has u file an idea and convert it.
func (w *delegateWorld) prd(t *testing.T, u *User, title string) *Prd {
	t.Helper()
	ctx := context.Background()
	idea, err := w.st.CreateIdea(ctx, u.ID, w.project.WorkspaceID, title, "")
	if err != nil {
		t.Fatal(err)
	}
	p, _, err := w.st.ConvertIdea(ctx, u.ID, idea.ID)
	if err != nil {
		t.Fatal(err)
	}
	return p
}

func (w *delegateWorld) prdStatus(t *testing.T, u *User, id uuid.UUID, to string, reason ...string) *Prd {
	t.Helper()
	p, err := w.st.UpdatePrdStatus(context.Background(), u.ID, id, to, nil, reason...)
	if err != nil {
		t.Fatalf("%s: %v", to, err)
	}
	return p
}

// The author and the workspace's managers delete a PRD, nobody else. Its chats,
// revisions and commits go, the task stays without its link, and the idea can
// be converted again.
func TestDeletingAPrdKeepsTasksAndFreesItsIdea(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	for _, by := range []*User{w.other, w.owner} { // the author, and a manager
		p := w.prd(t, w.other, "Checkout")
		if _, err := st.CreateRevision(ctx, w.other.ID, p.ID, nil); err != nil {
			t.Fatal(err)
		}
		if _, err := st.UpdateRoadmapNode(ctx, w.owner.ID, w.card.ID, RoadmapNodeFields{PrdID: &p.ID, PrdSection: sptr("goals")}); err != nil {
			t.Fatal(err)
		}
		_, err := st.ReadPrdContents(ctx, w.member.ID, p.ID)
		wantErr(t, "a member counts", err, ErrForbidden)
		wantErr(t, "a member deletes", st.DeletePrd(ctx, w.member.ID, p.ID), ErrForbidden)
		c, err := st.ReadPrdContents(ctx, by.ID, p.ID)
		if err != nil || *c != (PrdContents{Chats: 1, Revisions: 1, Tasks: 1}) {
			t.Errorf("contents = %+v (%v), want one chat, one revision, one task", c, err)
		}
		wantErr(t, "delete", st.DeletePrd(ctx, by.ID, p.ID), nil)
		_, err = st.GetPrdForMember(ctx, p.ID, w.other.ID)
		wantErr(t, "read it again", err, ErrNotFound)
		if n, err := st.GetRoadmapNode(ctx, w.owner.ID, w.card.ID); err != nil || n.PrdID != nil {
			t.Errorf("the task = %+v (%v), want it kept without a PRD", n, err)
		}
		again, _, err := st.ConvertIdea(ctx, w.other.ID, *p.IdeaID)
		if err != nil || again.ID == p.ID {
			t.Errorf("convert the idea again: %v", err)
		}
	}
}

func TestMovingAPrd(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	reader := mkUser(t, st) // in the workspace, named nowhere
	ws, err := st.GetWorkspaceForMember(ctx, w.project.WorkspaceID, w.owner.ID)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.JoinWorkspace(ctx, reader.ID, ws.Code); err != nil {
		t.Fatal(err)
	}
	hidden, err := st.CreateProject(ctx, w.owner.ID, ws.ID, "Hidden", "")
	if err != nil {
		t.Fatal(err)
	}
	w.restrict(t, w.owner, PageProject, hidden.ID)
	w.share(t, PageProject, hidden.ID, w.member, AccessView, true)
	p := w.prd(t, w.other, "Checkout")
	move := func(u *User, to *uuid.UUID) (*Prd, error) { return st.MovePrd(ctx, u.ID, p.ID, to) }
	reads := func(what string, u *User, want error) {
		t.Helper()
		_, err := st.GetPrdForMember(ctx, p.ID, u.ID)
		wantErr(t, what, err, want)
	}

	_, err = move(w.member, nil)
	wantErr(t, "neither author nor manager", err, ErrForbidden)
	_, err = move(w.other, &w.project.ID)
	wantErr(t, "into a project the author only reads", err, ErrForbidden)
	_, err = move(w.other, &hidden.ID)
	wantErr(t, "into a project the author cannot open", err, ErrNotFound)
	elsewhere, err := st.CreateWorkspace(ctx, w.owner.ID, "Elsewhere", "")
	if err != nil {
		t.Fatal(err)
	}
	far, err := st.CreateProject(ctx, w.owner.ID, elsewhere.ID, "Far", "")
	if err != nil {
		t.Fatal(err)
	}
	_, err = move(w.owner, &far.ID)
	wantErr(t, "into another workspace", err, ErrPrdPlace)

	w.share(t, PageProject, w.project.ID, w.other, AccessEdit, true)
	if moved, err := move(w.other, &w.project.ID); err != nil || moved.ProjectID == nil || *moved.ProjectID != w.project.ID || moved.Restricted {
		t.Fatalf("the author moves it = %+v (%v), want it in the project, open", moved, err)
	}
	if got, err := st.PrdByProject(ctx, w.owner.ID, w.project.ID); err != nil || got == nil || got.ID != p.ID {
		t.Errorf("the project's PRD = %+v (%v), want the moved one", got, err)
	}
	// A task of the first project keeps its link wherever the PRD goes.
	if _, err := st.UpdateRoadmapNode(ctx, w.owner.ID, w.card.ID, RoadmapNodeFields{PrdSection: sptr("goals")}); err != nil {
		t.Fatal(err)
	}
	reads("open", reader, nil)
	if _, err := move(w.owner, &hidden.ID); err != nil {
		t.Fatal(err)
	}
	reads("inside the hidden project", reader, ErrNotFound)
	reads("someone the hidden project names", w.member, nil)
	linked := func(what string, u *User, want bool) {
		t.Helper()
		n, err := st.GetRoadmapNode(ctx, u.ID, w.card.ID)
		if err != nil || (n.Prd != nil) != want {
			t.Errorf("%s: link = %+v (%v), want shown = %v", what, n, err, want)
		}
	}
	linked("the task names it to a manager", w.owner, true)
	linked("and not to who cannot open it", reader, false)
	// Out of it, a move does not open what was hidden.
	if moved, err := move(w.owner, nil); err != nil || moved.ProjectID != nil || !moved.Restricted {
		t.Fatalf("out of the hidden project = %+v (%v), want no project and restricted", moved, err)
	}
	reads("still hidden", reader, ErrNotFound)
	reads("still named", w.member, nil)
}

// A change of the text ends an approval in the same write; saving what is
// already there does not.
func TestAChangeEndsAnApproval(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	p := w.prd(t, w.other, "Checkout")
	save := func(title *string, sections map[string]string, want string) {
		t.Helper()
		got, err := st.UpdateSections(ctx, w.other.ID, p.ID, title, sections, nil)
		if err != nil || got.Status != want {
			t.Errorf("save %v %v: status = %+v (%v), want %s", title, sections, got, err, want)
		}
	}
	approve := func() {
		t.Helper()
		w.prdStatus(t, w.other, p.ID, "reviewing")
		w.prdStatus(t, w.owner, p.ID, "approved")
	}
	save(nil, map[string]string{"goals": "Sell"}, "draft")
	approve()
	save(sptr("Checkout"), map[string]string{"goals": "Sell"}, "approved")
	save(nil, map[string]string{"goals": "Sell more"}, "draft")
	approve()
	save(sptr("Checkout v2"), nil, "draft")
	w.prdStatus(t, w.other, p.ID, "reviewing")
	save(nil, map[string]string{"goals": "Sell"}, "reviewing")
}

// Why a PRD was rejected reaches the author and stays on it until the next
// request for review.
func TestARejectionSaysWhy(t *testing.T) {
	w := newDelegateWorld(t)
	p := w.prd(t, w.other, "Checkout")
	w.prdStatus(t, w.other, p.ID, "reviewing")
	if got := w.prdStatus(t, w.owner, p.ID, "rejected", "no numbers"); got.ReviewNote != "no numbers" {
		t.Errorf("rejected with %q, want the reason", got.ReviewNote)
	}
	ns, _, err := w.st.ListNotices(context.Background(), w.other.ID)
	if err != nil || len(ns) != 1 || ns[0].Kind != "review_rejected" || ns[0].Note != "no numbers" {
		t.Errorf("the author's notices = %+v (%v), want the rejection with its reason", ns, err)
	}
	if got := w.prdStatus(t, w.other, p.ID, "draft"); got.ReviewNote != "no numbers" {
		t.Errorf("back in draft with %q, want the reason kept", got.ReviewNote)
	}
	if got := w.prdStatus(t, w.other, p.ID, "reviewing"); got.ReviewNote != "" {
		t.Errorf("in review again with %q, want no reason", got.ReviewNote)
	}
}
