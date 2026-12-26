package store

import (
	"context"
	"testing"

	"github.com/google/uuid"
)

// "Not now" closes the request and tells whoever asked, without the title of
// a page that stays closed to them; until then the page counts as asked for.
func TestAccessCanBeRefused(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx, o := w.st, context.Background(), w.other
	outsider := mkUser(t, st)
	if err := st.ReadQuietNotices(ctx, w.member.ID); err != nil {
		t.Fatal(err)
	}
	w.restrict(t, w.member, PageTask, w.payments.ID)
	asked := func(u *User) int {
		t.Helper()
		ids, err := st.AskedAccess(ctx, u.ID)
		if err != nil {
			t.Fatal(err)
		}
		return len(ids)
	}
	for _, u := range []*User{o, outsider} {
		for _, id := range []uuid.UUID{w.payments.ID, uuid.New()} {
			if err := st.AskAccess(ctx, u.ID, PageTask, id, ""); err != nil {
				t.Fatal(err)
			}
		}
	}
	if n := asked(o); n != 1 {
		t.Errorf("asked = %d pages, want Payments", n)
	}
	if n := asked(outsider); n != 0 {
		t.Errorf("outsider asked = %d pages, want nothing that shows whether a page exists", n)
	}
	// Read is not answered: it stays asked, once.
	if err := st.ReadQuietNotices(ctx, w.member.ID); err != nil {
		t.Fatal(err)
	}
	if err := st.AskAccess(ctx, o.ID, PageTask, w.payments.ID, ""); err != nil {
		t.Fatal(err)
	}
	ns, _, err := st.ListNotices(ctx, w.member.ID)
	if err != nil || len(ns) != 2 {
		t.Fatalf("inbox = %+v (%v), want one request and the old handover", ns, err)
	}
	var id uuid.UUID
	for _, n := range ns {
		if n.Kind == "access_asked" {
			id = n.ID
		}
	}
	wantErr(t, "someone else answers", st.RefuseAccess(ctx, w.owner.ID, id), ErrNotFound)
	wantErr(t, "the asker answers", st.RefuseAccess(ctx, o.ID, id), ErrNotFound)
	wantErr(t, "not now", st.RefuseAccess(ctx, w.member.ID, id), nil)
	wantErr(t, "twice", st.RefuseAccess(ctx, w.member.ID, id), ErrNotFound)
	wantInbox(t, st, w.member, "answered", "assigned Payments read")
	wantInbox(t, st, o, "told, with no title", "access_refused ")
	if n := asked(o); n != 0 {
		t.Errorf("asked = %d pages after the answer, want none", n)
	}
}

func TestAHandoverNoticeCarriesItsNoteAndHandingBackIsCalledThat(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	if _, err := st.DelegateRoadmapNode(ctx, w.member.ID, w.card.ID, w.other.ID, "Start with Visa"); err != nil {
		t.Fatal(err)
	}
	last := func(u *User) Notice {
		t.Helper()
		ns, _, err := st.ListNotices(ctx, u.ID)
		if err != nil || len(ns) == 0 {
			t.Fatalf("no notice for %s (%v)", u.Username, err)
		}
		return ns[0]
	}
	if n := last(w.other); n.Kind != "assigned" || n.Note != "Start with Visa" {
		t.Errorf("handed over = %s %q, want assigned with the note", n.Kind, n.Note)
	}
	if _, err := st.HandBackRoadmapNode(ctx, w.other.ID, w.card.ID, "No time"); err != nil {
		t.Fatal(err)
	}
	if n := last(w.member); n.Kind != "returned" || n.Note != "No time" || n.Title != "Card" {
		t.Errorf("handed back = %s %q about %s, want returned with the note", n.Kind, n.Note, n.Title)
	}

	ups, err := st.ListProjectUpdates(ctx, w.owner.ID, w.project.ID, 2, nil)
	if err != nil {
		t.Fatal(err)
	}
	for i, want := range [][2]string{{w.other.Username, w.member.Username}, {w.member.Username, w.other.Username}} {
		if u := ups[i]; u.AuthorName != want[0] || u.ToName != want[1] {
			t.Errorf("feed row %q: %s to %s, want %v", u.Content, u.AuthorName, u.ToName, want)
		}
	}
}

func TestAReviewTellsTheManagersAndItsOutcomeTheAuthor(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	idea, err := st.CreateIdea(ctx, w.other.ID, w.project.WorkspaceID, "Checkout", "")
	if err != nil {
		t.Fatal(err)
	}
	prd, _, err := st.ConvertIdea(ctx, w.other.ID, idea.ID)
	if err != nil {
		t.Fatal(err)
	}
	status := func(u *User, to string) {
		t.Helper()
		if _, err := st.UpdatePrdStatus(ctx, u.ID, prd.ID, to, nil); err != nil {
			t.Fatalf("%s: %v", to, err)
		}
	}
	if err := st.ReadQuietNotices(ctx, w.member.ID); err != nil {
		t.Fatal(err)
	}
	status(w.other, "reviewing")
	wantInbox(t, st, w.owner, "the manager", "review_asked Checkout")
	wantInbox(t, st, w.member, "a member", "assigned Payments read")
	status(w.owner, "rejected")
	wantInbox(t, st, w.owner, "decided")
	wantInbox(t, st, w.other, "the author, rejected", "review_rejected Checkout")
	status(w.other, "draft")
	wantInbox(t, st, w.other, "the author went on")
	status(w.other, "reviewing")
	status(w.owner, "approved")
	wantInbox(t, st, w.other, "the author, approved", "review_approved Checkout")
}
