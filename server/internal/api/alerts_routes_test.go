package api

import (
	"net/http"
	"testing"
	"time"
)

func TestAlertsWaitForThePerson(t *testing.T) {
	w := newRouteWorld(t)
	late := w.roadmapNode(t, "Ship it")
	yesterday := time.Now().UTC().AddDate(0, 0, -1).Format(time.DateOnly)
	w.must(t, w.owner, "PATCH", "/api/v1/roadmap/"+late, `{"deadline":"`+yesterday+`"}`, http.StatusOK)
	alerts := func(as routeUser) alertsView {
		t.Helper()
		return decodeAs[alertsView](t, w.must(t, as, "GET", "/api/v1/alerts", "", http.StatusOK))
	}
	if a := alerts(w.owner); len(a.Late) != 1 || a.LateRead || len(a.Urgent) != 0 {
		t.Fatalf("owner = %+v, want one late task, unread", a)
	}
	if a := alerts(w.member); len(a.Late) != 0 || !a.LateRead {
		t.Fatalf("member = %+v, want nothing late", a)
	}
	w.must(t, w.owner, "POST", "/api/v1/alerts/late/read", "", http.StatusOK)
	if a := alerts(w.owner); len(a.Late) != 1 || !a.LateRead {
		t.Fatalf("read = %+v, want it read, still late", a)
	}

	urgent := "/api/v1/roadmap/" + late + "/urgent"
	w.must(t, w.member, "POST", urgent, `{"reason":"  "}`, http.StatusBadRequest)
	n := decodeAs[noticeView](t, w.must(t, w.member, "POST", urgent, `{"reason":"Customers wait"}`, http.StatusCreated))
	if a := alerts(w.owner); len(a.Urgent) != 1 || a.Urgent[0].Note != "Customers wait" || a.Urgent[0].Read || a.Urgent[0].Page.ID != late {
		t.Fatalf("urgent = %+v, want the request, unread", a.Urgent)
	}
	w.must(t, w.owner, "POST", "/api/v1/alerts/"+n.ID+"/read", "", http.StatusOK)
	if a := alerts(w.member); len(a.Sent) != 1 || !a.Sent[0].Read {
		t.Fatalf("sent = %+v, want it read", a.Sent)
	}
	w.must(t, w.member, "DELETE", urgent, "", http.StatusOK)
	w.must(t, w.member, "DELETE", urgent, "", http.StatusNotFound)
	w.must(t, w.member, "POST", "/api/v1/roadmap/"+late+"/access/ask", `{"note":""}`, http.StatusAccepted)
}

func TestAskedPagesAreListedUntilAnswered(t *testing.T) {
	w := newRouteWorld(t)
	node := w.roadmapNode(t, "Secret")
	w.must(t, w.owner, "PATCH", "/api/v1/roadmap/"+node+"/access", `{"restricted":true}`, http.StatusOK)
	alerts := func(as routeUser) alertsView {
		t.Helper()
		return decodeAs[alertsView](t, w.must(t, as, "GET", "/api/v1/alerts", "", http.StatusOK))
	}
	for _, as := range []routeUser{w.member, w.outsider} {
		w.must(t, as, "POST", "/api/v1/roadmap/"+node+"/access/ask", `{"note":""}`, http.StatusAccepted)
	}
	if a := alerts(w.member); len(a.Asked) != 1 || a.Asked[0] != node {
		t.Fatalf("member asked = %v, want the task", a.Asked)
	}
	if a := alerts(w.outsider); len(a.Asked) != 0 {
		t.Fatalf("outsider asked = %v, want nothing", a.Asked)
	}
	quiet := alerts(w.owner).Quiet
	if len(quiet) != 1 {
		t.Fatalf("owner = %+v, want one request", quiet)
	}
	refuse := "/api/v1/alerts/" + quiet[0].ID + "/refuse"
	w.must(t, w.outsider, "POST", refuse, "", http.StatusNotFound)
	w.must(t, w.owner, "POST", refuse, "", http.StatusOK)
	a := alerts(w.member)
	if len(a.Asked) != 0 || len(a.Quiet) != 1 || a.Quiet[0].Kind != "access_refused" || a.Quiet[0].Page.Title != "" {
		t.Fatalf("member = %+v, want the answer without a title", a)
	}
}

func TestARemovedMemberReadsItWithNoWayBack(t *testing.T) {
	w := newRouteWorld(t)
	w.must(t, w.owner, "DELETE", "/api/v1/workspaces/"+w.project.WorkspaceID.String()+"/members/"+w.member.ID.String(), "", http.StatusOK)
	a := decodeAs[alertsView](t, w.must(t, w.member, "GET", "/api/v1/alerts", "", http.StatusOK))
	if len(a.Quiet) != 1 || a.Quiet[0].Kind != "removed" || a.Quiet[0].From == "" || a.Quiet[0].Page != (pageRefView{Kind: "workspace", Title: "Route tests"}) {
		t.Fatalf("messages = %+v, want one that they were removed, with no id to open", a.Quiet)
	}
}

func TestABadRepositoryAddressSaysSo(t *testing.T) {
	w := newRouteWorld(t)
	code, body := putRepo(t, w, "https://gitlab.com/foo/bar")
	expect(t, "a GitLab address", code, body, http.StatusBadRequest)
	if got := decodeAs[struct{ Code string }](t, body).Code; got != "github_repo_url_invalid" {
		t.Errorf("code = %q, want github_repo_url_invalid", got)
	}
}
