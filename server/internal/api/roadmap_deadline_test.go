package api

import (
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"
)

// Agreed dates and the list of everything due (docs/architecture/roadmap-tree.md,
// "Deadlines") on real PostgreSQL.

func (w *treeWorld) node(t *testing.T, as routeUser, id uuid.UUID) roadmapNodeView {
	t.Helper()
	return decodeAs[roadmapNodeReadView](t, w.must(t, as, "GET", nodePath(id), "", http.StatusOK)).Node
}

// stands is one line for a date as someone sees it.
func stands(n roadmapNodeView) string {
	if n.Deadline == nil {
		return "no date"
	}
	s, a := (*n.Deadline)[:10], n.Agreement
	if a == nil {
		return s
	}
	if a.Agreed {
		s += " agreed"
	}
	if a.Waits {
		s += " waits"
	}
	if a.First != nil {
		s += " first " + *a.First
	}
	if a.Suggested != nil {
		s += " suggested " + *a.Suggested
	}
	if a.Answer != "" {
		s += " → " + a.Answer
	}
	return s
}

func TestTwoSidesAgreeOnADate(t *testing.T) {
	w := newTreeWorld(t)
	id := w.shipping.ID
	w.delegate(t, w.owner, id, w.member.ID, "", http.StatusOK)
	agent := routeUser{w.owner.User, agentTokenFor(t, w.owner.ID)}
	set := func(as routeUser, date, reason string, want int, code string) {
		t.Helper()
		body := w.must(t, as, "PATCH", nodePath(id), `{"deadline":"`+date+`","deadlineReason":"`+reason+`"}`, want)
		if !strings.Contains(string(body), code) {
			t.Fatalf("set %s answered %s, want %s", date, body, code)
		}
	}
	answer := func(as routeUser, action, date, note string, want int) {
		t.Helper()
		w.must(t, as, "POST", nodePath(id)+"/deadline", `{"action":"`+action+`","date":"`+date+`","note":"`+note+`"}`, want)
	}
	see := func(step, owner, member string) {
		t.Helper()
		if got := stands(w.node(t, w.owner, id)); got != owner {
			t.Fatalf("%s: the owner sees %q, want %q", step, got, owner)
		}
		if got := stands(w.node(t, w.member, id)); got != member {
			t.Fatalf("%s: the member sees %q, want %q", step, got, member)
		}
	}

	set(w.member, "2026-12-28", "", http.StatusOK, "")
	set(w.member, "2026-12-29", "", http.StatusOK, "") // their own date so far
	see("in charge gave it", "2026-12-29 waits → agree", "2026-12-29 waits")
	set(w.owner, "2026-12-30", "", http.StatusOK, "")
	see("given from above", "2026-12-30 waits", "2026-12-30 waits → agree")
	set(w.member, "2027-01-04", "", http.StatusConflict, "deadline_suggest")
	set(w.member, "2026-12-30", "", http.StatusOK, "") // the same day moves nothing
	answer(w.member, "agree", "2026-12-29", "", http.StatusConflict)
	answer(w.owner, "agree", "2026-12-30", "", http.StatusForbidden)
	answer(w.member, "agree", "2026-12-30", "", http.StatusOK)
	see("agreed", "2026-12-30 agreed first 2026-12-30", "2026-12-30 agreed first 2026-12-30")

	if o, m := w.node(t, w.owner, id).Agreement, w.node(t, w.member, id).Agreement; !o.MaySet || m.MaySet {
		t.Fatalf("agreed: the owner may set it %v, the member %v; want only the owner", o.MaySet, m.MaySet)
	}
	set(w.owner, "2027-01-02", "", http.StatusBadRequest, "deadline_reason")
	set(w.member, "", "tired", http.StatusConflict, "deadline_suggest")
	answer(w.member, "suggest", "2027-01-04", "", http.StatusBadRequest)
	answer(w.member, "suggest", "2027-01-04", "parts are late", http.StatusOK)
	see("suggested", "2026-12-30 agreed first 2026-12-30 suggested 2027-01-04 → decide", "2026-12-30 agreed first 2026-12-30 suggested 2027-01-04")
	answer(w.member, "accept", "2027-01-04", "", http.StatusForbidden)
	answer(agent, "accept", "2027-01-04", "", http.StatusForbidden)
	answer(w.owner, "decline", "2027-01-04", "", http.StatusOK)
	answer(w.owner, "accept", "2027-01-04", "", http.StatusConflict) // no longer there
	answer(w.member, "suggest", "2027-01-05", "parts are later", http.StatusOK)
	answer(w.owner, "accept", "2027-01-05", "", http.StatusOK)
	see("accepted", "2027-01-05 agreed first 2026-12-30", "2027-01-05 agreed first 2026-12-30")

	set(w.owner, "2027-01-03", "the launch moved", http.StatusOK, "")
	see("moved", "2027-01-03 waits first 2026-12-30", "2027-01-03 waits first 2026-12-30 → agree")
	if a := w.node(t, w.member, id).Agreement; a.Note != "the launch moved" || a.By != w.owner.Username {
		t.Fatalf("the move says %q by %q, want the reason by the owner", a.Note, a.By)
	}

	// The owner's agent may suggest; the person in charge still has to agree
	// once the owner accepts it.
	answer(agent, "suggest", "2027-01-06", "two tasks wait on this", http.StatusOK)
	answer(w.owner, "accept", "2027-01-06", "", http.StatusOK)
	see("the agent's date", "2027-01-06 waits first 2026-12-30", "2027-01-06 waits first 2026-12-30 → agree")
	answer(w.member, "agree", "2027-01-06", "", http.StatusOK)

	// A new person in charge has agreed to nothing yet.
	w.delegate(t, w.owner, id, w.owner.ID, "", http.StatusOK)
	see("handed over", "2027-01-06 first 2026-12-30", "2027-01-06 first 2026-12-30")
	if n := len(w.feedKinds(t, w.owner)["node_deadline"]); n != 9 {
		t.Errorf("%d feed rows about the date, want one per agreed step and move", n)
	}
}

func TestADateOfOnesOwnAsksNobody(t *testing.T) {
	w := newTreeWorld(t)
	w.delegate(t, w.owner, w.payments.ID, w.member.ID, "", http.StatusOK)
	// The member is in charge below Payments and above it too: both sides.
	w.must(t, w.member, "PATCH", nodePath(w.card.ID), `{"deadline":"2026-12-30T23:30:00-05:00"}`, http.StatusOK)
	for _, as := range []routeUser{w.owner, w.member} {
		if got := stands(w.node(t, as, w.card.ID)); got != "2026-12-30" {
			t.Errorf("%s sees %q, want the day as written and nothing to answer", as.Username, got)
		}
	}
}

func TestDeadlinesListsWhatYouManageByTheWorkspacesDay(t *testing.T) {
	w := newTreeWorld(t)
	w.delegate(t, w.owner, w.payments.ID, w.member.ID, "", http.StatusOK)
	w.must(t, w.owner, "PATCH", nodePath(w.card.ID), `{"deadline":"2026-12-30"}`, http.StatusOK)
	w.must(t, w.member, "POST", w.proj()+"/roadmap", `{"title":"Refunds","parentId":"`+w.payments.ID.String()+`"}`, http.StatusCreated)
	w.must(t, w.owner, "PATCH", nodePath(w.payments.ID), `{"deadline":"2026-12-31"}`, http.StatusOK)
	list := func(as routeUser, query string) string {
		t.Helper()
		var out []string
		for _, d := range decodeAs[[]deadlineView](t, w.must(t, as, "GET", "/api/v1/deadlines"+query, "", http.StatusOK)) {
			out = append(out, d.Title+" "+d.Due+" "+d.InCharge)
		}
		return strings.Join(out, ", ")
	}
	m := w.member.Username
	ws := "/api/v1/workspaces/" + w.project.WorkspaceID.String()
	w.pinClock(time.Date(2026, 12, 30, 17, 0, 0, 0, time.UTC)) // 01:00 on the 31st in Shanghai
	if got, want := list(w.member, ""), "Card soon "+m+", Payments soon "+m+", Refunds none "+m; got != want {
		t.Fatalf("the member's list = %q, want %q", got, want)
	}
	w.must(t, w.owner, "PATCH", ws, `{"title":"T","timeZone":"Mars/Base"}`, http.StatusBadRequest)
	w.must(t, w.owner, "PATCH", ws, `{"title":"T","timeZone":"Asia/Shanghai"}`, http.StatusOK)
	if got := list(w.member, "?due=late"); got != "Card late "+m {
		t.Fatalf("late in Shanghai = %q, want Card", got)
	}
	if n := w.node(t, w.member, w.card.ID); n.Pressure != "overdue" || n.DaysLeft == nil || *n.DaysLeft != -1 {
		t.Errorf("Card: pressure %q, days left %v, want overdue by one", n.Pressure, n.DaysLeft)
	}
	if got := list(w.owner, "?due=late&person="+w.member.ID.String()); got != "Card late "+m {
		t.Errorf("the owner's list for the member = %q, want Card", got)
	}
	if got := list(w.owner, "?due=late&person=me"); got != "" {
		t.Errorf("the owner's own late list = %q, want nothing", got)
	}
	outsider := w.outsider
	if got := list(outsider, ""); got != "" {
		t.Errorf("someone outside sees %q", got)
	}
	w.must(t, outsider, "GET", "/api/v1/deadlines?workspace="+w.project.WorkspaceID.String(), "", http.StatusNotFound)
}
