package store

import (
	"context"
	"errors"
	"slices"
	"testing"
	"time"

	"github.com/google/uuid"
)

// inbox is what one person's open messages say, unread first: kind, page and,
// when read, "read".
func inbox(t *testing.T, st *Store, u *User) []string {
	t.Helper()
	ns, _, err := st.ListNotices(context.Background(), u.ID)
	if err != nil {
		t.Fatalf("notices of %s: %v", u.Username, err)
	}
	out := []string{}
	for _, n := range ns {
		s := n.Kind + " " + n.Title
		if n.Kind == "urgent" && n.SenderID == u.ID {
			s = "sent " + n.Title
		}
		if n.ReadAt != nil {
			s += " read"
		}
		out = append(out, s)
	}
	return out
}

func wantInbox(t *testing.T, st *Store, u *User, when string, want ...string) {
	t.Helper()
	if got := inbox(t, st, u); !slices.Equal(got, append([]string{}, want...)) {
		t.Errorf("%s: %q, want %q", when, got, want)
	}
}

func TestAnUrgentRequestFollowsItsTask(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	wantInbox(t, st, w.member, "handed Payments", "assigned Payments")
	if err := st.ReadQuietNotices(ctx, w.member.ID); err != nil {
		t.Fatal(err)
	}

	// Card has no owner of its own: the person in charge of Payments is asked.
	n, err := st.AskUrgently(ctx, w.other.ID, w.card.ID, "The launch waits")
	if err != nil || n.UserID != w.member.ID || n.Note != "The launch waits" {
		t.Fatalf("ask = %+v (%v), want it with whoever is in charge of Payments", n, err)
	}
	wantInbox(t, st, w.member, "asked", "urgent Card", "assigned Payments read")
	wantInbox(t, st, w.other, "the sender", "sent Card")
	wantInbox(t, st, w.owner, "anyone else")

	_, err = st.AskUrgently(ctx, w.other.ID, w.card.ID, "again")
	wantErr(t, "a second open one", err, ErrUrgentOpen)
	_, err = st.AskUrgently(ctx, w.member.ID, w.card.ID, "me")
	wantErr(t, "one's own task", err, ErrUrgentOwn)
	wantErr(t, "reading someone else's", st.ReadNotice(ctx, w.owner.ID, n.ID), ErrNotFound)
	wantErr(t, "the sender reading it", st.ReadNotice(ctx, w.other.ID, n.ID), ErrNotFound)
	wantErr(t, "reading the bell", st.ReadQuietNotices(ctx, w.member.ID), nil)
	wantInbox(t, st, w.member, "the bell leaves it unread", "urgent Card", "assigned Payments read")
	wantErr(t, "reading it", st.ReadNotice(ctx, w.member.ID, n.ID), nil)
	wantInbox(t, st, w.other, "read is not done", "sent Card read")

	// Payments goes to the owner: the request goes along and is unread again.
	if _, err := st.DelegateRoadmapNode(ctx, w.owner.ID, w.payments.ID, w.owner.ID, ""); err != nil {
		t.Fatal(err)
	}
	wantInbox(t, st, w.owner, "the new person in charge", "urgent Card")
	wantInbox(t, st, w.member, "the one before", "assigned Payments read")

	reason := "Cards are charged."
	for _, status := range []string{"in_progress", "done"} {
		if _, err := st.UpdateRoadmapNode(ctx, w.owner.ID, w.card.ID, RoadmapNodeFields{Status: &status, CompletionReason: &reason}); err != nil {
			t.Fatal(err)
		}
	}
	wantInbox(t, st, w.owner, "finished")
	wantInbox(t, st, w.other, "told", "finished Card")
	_, err = st.AskUrgently(ctx, w.other.ID, w.card.ID, "x")
	wantErr(t, "a finished task", err, ErrUrgentFinished)
}

// A task moved under another one, or a project with a new owner, takes its
// open requests along.
func TestAnUrgentRequestFollowsAMoveAndANewProjectOwner(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	if err := st.ReadQuietNotices(ctx, w.member.ID); err != nil {
		t.Fatal(err)
	}
	if _, err := st.AskUrgently(ctx, w.other.ID, w.card.ID, "The launch waits"); err != nil {
		t.Fatal(err)
	}
	if _, err := st.MoveRoadmapNode(ctx, w.owner.ID, w.card.ID, &w.shipping.ID, 0); err != nil {
		t.Fatal(err)
	}
	wantInbox(t, st, w.member, "out of their tree", "assigned Payments read")
	wantInbox(t, st, w.owner, "in charge of Shipping", "urgent Card")

	f := ProjectUpdateFields{Title: w.project.Title, Status: w.project.Status, OwnerID: &w.member.ID}
	if _, err := st.UpdateProject(ctx, w.owner.ID, w.project.ID, f); err != nil {
		t.Fatal(err)
	}
	wantInbox(t, st, w.owner, "the project's owner before")
	wantInbox(t, st, w.member, "its owner now", "urgent Card", "assigned Payments read")
}

func TestUrgentRequestsAreFewAndForThoseWhoSeeTheTask(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx, o := w.st, context.Background(), w.other
	for i := range UrgentPerDay {
		if _, err := st.AskUrgently(ctx, o.ID, w.card.ID, "now"); err != nil {
			t.Fatalf("ask %d: %v", i+1, err)
		}
		wantErr(t, "withdraw", st.WithdrawUrgent(ctx, o.ID, w.card.ID), nil)
	}
	wantInbox(t, st, w.member, "withdrawn ones are gone", "assigned Payments")
	wantErr(t, "nothing to withdraw", st.WithdrawUrgent(ctx, o.ID, w.card.ID), ErrNotFound)
	_, err := st.AskUrgently(ctx, o.ID, w.card.ID, "now")
	wantErr(t, "a sixth in a day", err, ErrUrgentLimit)

	w.restrict(t, w.member, PageTask, w.payments.ID)
	_, err = st.AskUrgently(ctx, o.ID, w.card.ID, "now")
	wantErr(t, "a task they cannot open", err, ErrNotFound)
}

func TestAskingForAccess(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx, o := w.st, context.Background(), w.other
	ask := func(id uuid.UUID) {
		t.Helper()
		if err := st.AskAccess(ctx, o.ID, PageTask, id, "I test it"); err != nil {
			t.Fatalf("ask: %v", err)
		}
	}
	if err := st.ReadQuietNotices(ctx, w.member.ID); err != nil {
		t.Fatal(err)
	}
	ask(w.payments.ID) // open to them already
	ask(uuid.New())    // not there: no different
	w.restrict(t, w.member, PageTask, w.payments.ID)
	ask(w.payments.ID)
	ask(w.payments.ID) // once is enough
	wantInbox(t, st, w.member, "asked", "access_asked Payments", "assigned Payments read")
	wantInbox(t, st, o, "the asker learns nothing")
	if err := st.SharePage(ctx, w.member.ID, PageTask, w.payments.ID, o.ID, PageGrant{Level: AccessView, Below: true}); err != nil {
		t.Fatal(err)
	}
	wantInbox(t, st, w.member, "answered", "assigned Payments read")
	wantInbox(t, st, o, "let in", "shared Payments")

	// What they can no longer open leaves the bell.
	if err := st.UnsharePage(ctx, w.member.ID, PageTask, w.payments.ID, o.ID); err != nil {
		t.Fatal(err)
	}
	wantInbox(t, st, o, "shut out")
}

func TestAnAnsweredSuggestionTellsWhoeverMadeIt(t *testing.T) {
	w := newDelegateWorld(t)
	st, ctx := w.st, context.Background()
	day := func(n int) time.Time { return time.Date(2027, 3, n, 12, 0, 0, 0, time.UTC) }
	first := day(1)
	if _, err := st.UpdateRoadmapNode(ctx, w.owner.ID, w.payments.ID, RoadmapNodeFields{Deadline: &first}); err != nil {
		t.Fatal(err)
	}
	for _, c := range []struct {
		action string
		date   time.Time
	}{{"decline", day(5)}, {"accept", day(7)}} {
		if _, err := st.AnswerDeadline(ctx, w.member.ID, w.payments.ID, DeadlineAnswer{Action: "suggest", Date: c.date, Note: "parts"}); err != nil {
			t.Fatal(err)
		}
		if _, err := st.AnswerDeadline(ctx, w.owner.ID, w.payments.ID, DeadlineAnswer{Action: c.action, Date: c.date}); err != nil {
			t.Fatal(err)
		}
	}
	wantInbox(t, st, w.member, "answered twice", "accepted Payments", "declined Payments", "assigned Payments")
	ns, _, _ := st.ListNotices(ctx, w.member.ID)
	if ns[0].Note != "2027-03-07" {
		t.Errorf("note = %q, want the day", ns[0].Note)
	}
	if err := st.EraseUser(ctx, w.owner.ID); err != nil && !errors.Is(err, ErrWorkspaceOwner) {
		t.Fatal(err)
	}
	wantInbox(t, st, w.member, "an erased sender takes their messages along, but for the workspace they left behind", "workspace_given Delegate probe")
}
