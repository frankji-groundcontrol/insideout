package store

import (
	"context"
	"errors"
	"slices"
	"testing"

	"github.com/google/uuid"
)

// Page access (docs/architecture/page-access.md) on real PostgreSQL, over the
// tree of roadmap_delegate_test.go: Payments, with Card and Refunds below it,
// is in member's charge; other is a plain member.

func titlesSeen(t *testing.T, w *delegateWorld, u *User) []string {
	t.Helper()
	nodes, err := w.st.ListRoadmap(context.Background(), u.ID, w.project.ID)
	if err != nil && !errors.Is(err, ErrNotFound) {
		t.Fatalf("list roadmap: %v", err)
	}
	var out []string
	for _, n := range nodes {
		out = append(out, n.Title)
	}
	slices.Sort(out)
	return out
}

func wantSeen(t *testing.T, w *delegateWorld, u *User, what string, want ...string) {
	t.Helper()
	slices.Sort(want)
	if got := titlesSeen(t, w, u); !slices.Equal(got, want) {
		t.Errorf("%s: sees %v, want %v", what, got, want)
	}
}

func wantErr(t *testing.T, what string, err, target error) {
	t.Helper()
	if !errors.Is(err, target) || (target == nil && err != nil) {
		t.Errorf("%s: want %v, got %v", what, target, err)
	}
}

func (w *delegateWorld) share(t *testing.T, kind PageKind, id uuid.UUID, u *User, level Access, below bool) {
	t.Helper()
	if err := w.st.SharePage(context.Background(), w.owner.ID, kind, id, u.ID, PageGrant{Level: level, Below: below}); err != nil {
		t.Fatalf("share: %v", err)
	}
}

func (w *delegateWorld) restrict(t *testing.T, as *User, kind PageKind, id uuid.UUID) {
	t.Helper()
	if err := w.st.SetPageRestricted(context.Background(), as.ID, kind, id, true); err != nil {
		t.Fatalf("restrict: %v", err)
	}
}

func TestARestrictedBranchIsGoneForOthers(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx, other := w.st, context.Background(), w.other.ID
	all := []string{"Root", "Payments", "Shipping", "Card", "Refunds", "Ship leaf"}
	wantSeen(t, w, w.other, "before", all...)
	wantErr(t, "a viewer restricting", st.SetPageRestricted(ctx, other, PageTask, w.payments.ID, true), ErrForbidden)

	w.restrict(t, w.member, PageTask, w.payments.ID) // whoever is in charge may
	wantSeen(t, w, w.other, "a plain member", "Root", "Shipping", "Ship leaf")
	wantSeen(t, w, w.member, "in charge", all...)
	wantSeen(t, w, w.owner, "the workspace owner", all...)

	_, err := st.GetRoadmapNode(ctx, other, w.card.ID)
	wantErr(t, "open a task below", err, ErrNotFound)
	_, err = st.ReadRoadmapGlance(ctx, other, w.payments.ID)
	wantErr(t, "glance", err, ErrNotFound)
	_, err = st.ListRoadmapEvidence(ctx, other, w.card.ID)
	wantErr(t, "evidence", err, ErrNotFound)
	_, err = st.ListNodeAssignments(ctx, other, w.payments.ID)
	wantErr(t, "assignments", err, ErrNotFound)
	_, err = st.UpdateRoadmapNode(ctx, other, w.card.ID, RoadmapNodeFields{Title: sptr("x")})
	wantErr(t, "edit", err, ErrNotFound)
	_, err = st.ReadPageAccess(ctx, other, PageTask, w.payments.ID)
	wantErr(t, "who can open it", err, ErrNotFound)

	// "Delegated Payments" is in the feed for those who see Payments.
	for u, want := range map[*User]int{w.other: 0, w.member: 1, w.owner: 1} {
		if ups, err := st.ListProjectUpdates(ctx, u.ID, w.project.ID, 0, nil); err != nil || len(ups) != want {
			t.Errorf("feed has %d rows (%v), want %d", len(ups), err, want)
		}
	}
	// Totals still count what is hidden.
	root, err := st.GetRoadmapNode(ctx, other, w.root.ID)
	if err != nil || root.Rollup.Leaves != 3 {
		t.Errorf("root counts %+v (%v), want 3 leaves", root.Rollup, err)
	}

	wantErr(t, "follow the parent again", st.SetPageRestricted(ctx, w.member.ID, PageTask, w.payments.ID, false), nil)
	wantSeen(t, w, w.other, "after", all...)
}

func TestAGrantOpensAPageAndWhatIsBelow(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx, other := w.st, context.Background(), w.other.ID
	w.restrict(t, w.owner, PageProject, w.project.ID)
	wantSeen(t, w, w.other, "a restricted project")
	if ps, err := st.ListProjectsForWorkspace(ctx, other, w.project.WorkspaceID); err != nil || len(ps) != 0 {
		t.Errorf("lists %d projects (%v), want none", len(ps), err)
	}

	w.share(t, PageTask, w.payments.ID, w.other, AccessView, false)
	wantSeen(t, w, w.other, "this page only", "Payments")
	w.share(t, PageTask, w.payments.ID, w.other, AccessEdit, true)
	wantSeen(t, w, w.other, "and below", "Payments", "Card", "Refunds")

	// The project is a name to them, and the path shows where the task sits.
	p, err := st.GetProjectForMember(ctx, w.project.ID, other)
	if err != nil || p.Access != AccessNone || p.Title == "" || p.Status != "" || p.OwnerID != nil {
		t.Errorf("project = %+v (%v), want its name alone", p, err)
	}
	read, err := st.ReadRoadmapNode(ctx, other, w.payments.ID)
	if err != nil || len(read.Ancestors) != 1 || read.Ancestors[0].Title != "Root" {
		t.Errorf("path = %+v (%v), want Root", read, err)
	}
	_, err = st.AddProjectUpdate(ctx, other, w.project.ID, "note", "hello")
	wantErr(t, "a note on a project they cannot open", err, ErrNotFound)

	// Edit changes the branch, not what it hangs from.
	n, err := st.CreateRoadmapNode(ctx, other, w.project.ID, &w.payments.ID, "Wallets", "")
	wantErr(t, "add below", err, nil)
	wantErr(t, "delete below", st.DeleteRoadmapNode(ctx, other, n.ID, false), nil)
	wantErr(t, "delete the page itself", st.DeleteRoadmapNode(ctx, other, w.payments.ID, false), ErrForbidden)
	_, err = st.CreateRoadmapNode(ctx, other, w.project.ID, nil, "Root 2", "")
	wantErr(t, "add at the top", err, ErrNotFound)
	// Choosing who is in charge lets someone in: Manage, on a restricted page.
	_, err = st.DelegateRoadmapNode(ctx, other, w.card.ID, other, "")
	wantErr(t, "an editor handing out a restricted task", err, ErrForbidden)
	wantErr(t, "an editor sharing", st.SharePage(ctx, other, PageTask, w.card.ID, other, PageGrant{Level: AccessManage}), ErrForbidden)

	w.share(t, PageTask, w.payments.ID, w.other, AccessManage, true)
	_, err = st.DelegateRoadmapNode(ctx, other, w.card.ID, other, "")
	wantErr(t, "a manager handing it out", err, nil)

	// Taken back: Card stays, they are in charge of it.
	wantErr(t, "unshare", st.UnsharePage(ctx, w.owner.ID, PageTask, w.payments.ID, other), nil)
	wantErr(t, "unshare twice", st.UnsharePage(ctx, w.owner.ID, PageTask, w.payments.ID, other), ErrNotFound)
	wantSeen(t, w, w.other, "in charge of Card", "Card")

	outsider := mkUser(t, st)
	wantErr(t, "sharing with an outsider", st.SharePage(ctx, w.owner.ID, PageTask, w.card.ID, outsider.ID, PageGrant{Level: AccessView}), ErrGranteeNotMember)
}

func TestAProjectEditorWorksOnThePlan(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx, other := w.st, context.Background(), w.other.ID
	w.share(t, PageProject, w.project.ID, w.other, AccessEdit, true)
	n, err := st.CreateRoadmapNode(ctx, other, w.project.ID, nil, "Second root", "")
	wantErr(t, "add a root", err, nil)
	_, err = st.DelegateRoadmapNode(ctx, other, w.shipping.ID, w.member.ID, "")
	wantErr(t, "hand out a task everyone sees", err, nil)
	_, err = st.MoveRoadmapNode(ctx, other, w.shipLeaf.ID, &n.ID, 0)
	wantErr(t, "move between roots", err, nil)
	_, err = st.UpdateProject(ctx, other, w.project.ID, ProjectUpdateFields{Title: "Renamed", Status: "active"})
	wantErr(t, "edit the project", err, nil)
	_, err = st.UpdateProject(ctx, other, w.project.ID, ProjectUpdateFields{Title: "Mine", Status: "active", OwnerID: &other})
	wantErr(t, "take the project", err, ErrHandoverNeedsAdmin)
	_, err = st.ReplaceRoadmapTree(ctx, other, w.project.ID, ReplaceOptions{}, RoadmapPlanNode{Title: "x"})
	wantErr(t, "replace the plan", err, ErrForbidden)

	// The database holds the same line without the store.
	for what, sql := range map[string]string{
		"restrict the project": `UPDATE insideout.projects SET restricted = true WHERE id = $1`,
		"take the project":     `UPDATE insideout.projects SET owner_id = insideout.current_user_id() WHERE id = $1`,
		"restrict its tasks":   `UPDATE insideout.roadmap_nodes SET restricted = true WHERE project_id = $1`,
		"share it": `INSERT INTO insideout.page_grants (workspace_id, project_id, user_id, level, created_by)
			SELECT workspace_id, id, owner_id, 3, insideout.current_user_id() FROM insideout.projects WHERE id = $1`,
	} {
		if _, err := asApp(t, st, other, "", sql, w.project.ID); !denied(err) {
			t.Errorf("an editor's raw SQL to %s: want 42501, got %v", what, err)
		}
	}
	if tag, err := asApp(t, st, other, "", `UPDATE insideout.page_grants SET level = 3 WHERE project_id = $1`, w.project.ID); err != nil || tag.RowsAffected() != 0 {
		t.Errorf("an editor raising their own grant changed %d rows (%v), want 0", tag.RowsAffected(), err)
	}
}

func TestRestrictingKeepsThePeopleNamed(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	w.share(t, PageProject, w.project.ID, w.other, AccessManage, true)
	third := mkUser(t, st)
	ws, err := st.GetWorkspaceForMember(ctx, w.project.WorkspaceID, w.owner.ID)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := st.JoinWorkspace(ctx, third.ID, ws.Code); err != nil {
		t.Fatal(err)
	}
	// other manages Payments only through the project; restricting it must not
	// lock them out, and third falls away with "everyone".
	w.restrict(t, w.other, PageTask, w.payments.ID)
	a, err := st.ReadPageAccess(ctx, w.other.ID, PageTask, w.payments.ID)
	if err != nil || !a.Restricted || a.Open || len(a.People) != 3 {
		t.Fatalf("access = %+v (%v), want it restricted to the owner, member and other", a, err)
	}
	for _, p := range a.People {
		if p.UserID == w.other.ID && (p.Own == nil || p.Own.Level != AccessManage) {
			t.Errorf("other = %+v, want their own Manage grant", p)
		}
		if p.UserID == w.member.ID && p.Reason != "in_charge" {
			t.Errorf("member = %+v, want in charge", p)
		}
	}
	wantSeen(t, w, third, "a member nobody named", "Root", "Shipping", "Ship leaf")
}

func TestLettingGoOfARestrictedTaskKeepsAViewOfIt(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	w.restrict(t, w.owner, PageTask, w.payments.ID)
	n, err := st.HandBackRoadmapNode(ctx, w.member.ID, w.payments.ID, "")
	if err != nil || n.Access != AccessView {
		t.Fatalf("hand back = %+v (%v), want the task still in view", n, err)
	}
	// Leaving the workspace takes shares along: coming back is a new start.
	if err := st.RemoveMember(ctx, w.member.ID, w.project.WorkspaceID, w.member.ID); err != nil {
		t.Fatalf("leave: %v", err)
	}
	ws, _ := st.GetWorkspaceForMember(ctx, w.project.WorkspaceID, w.owner.ID)
	if _, err := st.JoinWorkspace(ctx, w.member.ID, ws.Code); err != nil {
		t.Fatalf("rejoin: %v", err)
	}
	wantSeen(t, w, w.member, "back again", "Root", "Shipping", "Ship leaf")

	// Leaving, or being erased, while in charge of one works too.
	if _, err := st.DelegateRoadmapNode(ctx, w.owner.ID, w.payments.ID, w.member.ID, ""); err != nil {
		t.Fatal(err)
	}
	wantErr(t, "leave while in charge", st.RemoveMember(ctx, w.member.ID, w.project.WorkspaceID, w.member.ID), nil)
	if _, err := st.DelegateRoadmapNode(ctx, w.owner.ID, w.payments.ID, w.other.ID, ""); err != nil {
		t.Fatal(err)
	}
	wantErr(t, "erase while in charge", st.EraseUser(ctx, w.other.ID), nil)
	if n, err := st.GetRoadmapNode(ctx, w.owner.ID, w.payments.ID); err != nil || n.OwnerID != nil {
		t.Errorf("Payments = %+v (%v), want nobody in charge", n, err)
	}
}

func TestHiddenTasksStillBlockAndCount(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx, other := w.st, context.Background(), w.other.ID
	w.share(t, PageProject, w.project.ID, w.other, AccessEdit, true)
	add := func(node, on *RoadmapNode) {
		t.Helper()
		if _, err := st.AddRoadmapDependency(ctx, w.owner.ID, node.ID, on.ID); err != nil {
			t.Fatalf("link: %v", err)
		}
	}
	add(w.shipLeaf, w.card) // Ship leaf waits on Card, which waits on Last
	last, err := st.CreateRoadmapNode(ctx, w.owner.ID, w.project.ID, &w.root.ID, "Last", "")
	if err != nil {
		t.Fatal(err)
	}
	add(w.card, last)
	if err := st.SetPageRestricted(ctx, w.owner.ID, PageTask, w.payments.ID, true); err != nil {
		t.Fatal(err)
	}
	// Restricting named other on it, since the project names them; take that back.
	if err := st.UnsharePage(ctx, w.owner.ID, PageTask, w.payments.ID, other); err != nil {
		t.Fatal(err)
	}

	n, err := st.GetRoadmapNode(ctx, other, w.shipLeaf.ID)
	if err != nil || len(n.HiddenWaits) != 1 || n.HiddenWaits[0].ID != w.card.ID {
		t.Fatalf("Ship leaf = %+v (%v), want one hidden blocker", n, err)
	}
	g, err := st.ReadRoadmapGlance(ctx, other, w.shipping.ID)
	if err != nil || len(g.WaitsOn) != 1 || !g.WaitsOn[0].Restricted || g.WaitsOn[0].Title != "" {
		t.Errorf("glance waits on %+v (%v), want one restricted link without a title", g, err)
	}
	// The hidden Card waits on last: whoever holds it up is told.
	g, err = st.ReadRoadmapGlance(ctx, other, last.ID)
	if err != nil || len(g.Blocking) != 1 || !g.Blocking[0].Restricted || g.Blocking[0].Title != "" {
		t.Errorf("glance blocks %+v (%v), want one restricted link without a title", g, err)
	}
	// The cycle runs through a task they cannot see.
	_, err = st.AddRoadmapDependency(ctx, other, last.ID, w.shipLeaf.ID)
	wantErr(t, "a cycle through a hidden task", err, ErrDependencyCycle)
	wantErr(t, "deleting a branch that holds a hidden task", st.DeleteRoadmapNode(ctx, other, w.root.ID, true), ErrHiddenTasks)
	wantErr(t, "someone who sees it all", st.DeleteRoadmapNode(ctx, w.owner.ID, w.root.ID, true), nil)
}

func TestARestrictedPrdAndTheProjectBuiltFromIt(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx, other := w.st, context.Background(), w.other.ID
	idea, err := st.CreateIdea(ctx, w.member.ID, w.project.WorkspaceID, "Quiet plan", "")
	if err != nil {
		t.Fatal(err)
	}
	prd, _, err := st.ConvertIdea(ctx, w.member.ID, idea.ID)
	if err != nil {
		t.Fatal(err)
	}
	if got, err := st.GetPrdForMember(ctx, prd.ID, other); err != nil || got.Access != AccessView {
		t.Fatalf("an open PRD = %+v (%v), want View", got, err)
	}
	_, err = st.UpdateSections(ctx, other, prd.ID, nil, map[string]string{"goals": "x"}, nil)
	wantErr(t, "a viewer's edit", err, ErrForbidden)

	w.restrict(t, w.member, PagePrd, prd.ID)
	_, err = st.GetPrdForMember(ctx, prd.ID, other)
	wantErr(t, "open it", err, ErrNotFound)
	if list, err := st.ListWorkspacePrds(ctx, other, w.project.WorkspaceID); err != nil || len(list) != 0 {
		t.Errorf("the PRD list has %d rows (%v), want none", len(list), err)
	}
	if err := st.SharePage(ctx, w.member.ID, PagePrd, prd.ID, other, PageGrant{Level: AccessEdit, Below: true}); err != nil {
		t.Fatal(err)
	}
	got, err := st.UpdateSections(ctx, other, prd.ID, nil, map[string]string{"goals": "x"}, nil)
	if err != nil || got.Access != AccessEdit {
		t.Errorf("an editor's edit = %+v (%v)", got, err)
	}

	// The project carries the PRD's title: it starts restricted, for the same people.
	p, err := st.EnsureProjectForPrd(ctx, w.member.ID, prd.ID)
	if err != nil || !p.Restricted {
		t.Fatalf("built project = %+v (%v), want it restricted", p, err)
	}
	if q, err := st.GetProjectForMember(ctx, p.ID, other); err != nil || q.Access != AccessEdit {
		t.Errorf("the editor's project = %+v (%v), want Edit", q, err)
	}
	third := mkUser(t, st)
	ws, _ := st.GetWorkspaceForMember(ctx, w.project.WorkspaceID, w.owner.ID)
	if _, err := st.JoinWorkspace(ctx, third.ID, ws.Code); err != nil {
		t.Fatal(err)
	}
	_, err = st.GetProjectForMember(ctx, p.ID, third.ID)
	wantErr(t, "a member nobody named", err, ErrNotFound)
}
