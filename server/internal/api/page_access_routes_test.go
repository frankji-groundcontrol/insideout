package api

import (
	"net/http"
	"strings"
	"testing"
)

// Nothing a member may not open leaks through any read, by title or by text:
// the walk asks every read of a project, a task and a PRD.
func TestRestrictedPagesDoNotLeak(t *testing.T) {
	w := newCoverageWorld(t)
	const secret = "Zephyr"
	other := w.newMember(t, "other")
	root := w.roadmapNode(t, "Open root")
	add := func(parent, title string) string {
		return decodeAs[roadmapNodeView](t, w.must(t, w.owner, "POST", w.proj()+"/roadmap", `{"title":`+js(title)+`,"parentId":`+js(parent)+`}`, http.StatusCreated)).ID
	}
	hidden := add(root, secret+" task")
	below := add(hidden, secret+" child")
	open := add(root, "Open leaf")
	w.must(t, w.owner, "POST", "/api/v1/roadmap/"+open+"/dependencies", `{"dependsOnId":`+js(below)+`}`, http.StatusCreated)
	w.must(t, w.owner, "POST", "/api/v1/roadmap/"+hidden+"/delegate", `{"toUserId":`+js(w.member.ID.String())+`}`, http.StatusOK)
	prd, _ := w.convertedPrd(t, w.member, secret+" PRD")
	w.must(t, w.member, "PATCH", "/api/v1/roadmap/"+hidden+"/access", `{"restricted":true}`, http.StatusOK)
	w.must(t, w.member, "PATCH", "/api/v1/prds/"+prd+"/access", `{"restricted":true}`, http.StatusOK)

	for _, path := range []string{w.ws() + "/projects", w.ws() + "/prds", w.ws() + "/ideas", w.ws() + "/roadmap/mine", "/api/v1/roadmap/mine",
		w.proj(), w.proj() + "/updates", w.proj() + "/roadmap", w.proj() + "/roadmap?root=" + root, w.proj() + "/roadmap/steps", w.proj() + "/roadmap/progress",
		w.proj() + "/roadmap/steps?root=" + open, w.proj() + "/guide", w.proj() + "/presence", "/api/v1/agent/context?project_id=" + w.project.ID.String(),
		"/api/v1/roadmap/" + root, "/api/v1/roadmap/" + root + "/glance", "/api/v1/roadmap/" + open, "/api/v1/roadmap/" + open + "/glance",
	} {
		if body := w.must(t, other, "GET", path, "", http.StatusOK); strings.Contains(body, secret) {
			t.Errorf("GET %s tells a member about a restricted page: %s", path, body)
		}
		w.must(t, w.owner, "GET", path, "", http.StatusOK)
	}
	for _, path := range []string{"/api/v1/roadmap/" + hidden, "/api/v1/roadmap/" + below, "/api/v1/roadmap/" + hidden + "/glance", "/api/v1/roadmap/" + hidden + "/evidence",
		"/api/v1/roadmap/" + hidden + "/assignments", "/api/v1/roadmap/" + hidden + "/access", w.proj() + "/roadmap?root=" + hidden,
		"/api/v1/prds/" + prd, "/api/v1/prds/" + prd + "/view?audience=decision", "/api/v1/prds/" + prd + "/readiness", "/api/v1/prds/" + prd + "/export?format=markdown",
		"/api/v1/prds/" + prd + "/commits", "/api/v1/prds/" + prd + "/revisions", "/api/v1/prds/" + prd + "/access",
	} {
		status, body := w.call(other, "GET", path, "")
		if strings.Contains(body, secret) || (status != http.StatusNotFound && strings.TrimSpace(body) != "[]") {
			t.Errorf("GET %s = %d %s, want it unknown", path, status, body)
		}
	}
	// What waits on it says so, without saying what it is.
	n := decodeAs[struct{ Node roadmapNodeView }](t, w.must(t, other, "GET", "/api/v1/roadmap/"+open, "", http.StatusOK)).Node
	if len(n.RestrictedWaits) != 1 || n.RestrictedWaits[0].ID != below || n.Access != "view" {
		t.Errorf("the open leaf = %+v, want one restricted blocker", n)
	}
}

func TestPageAccessRoutes(t *testing.T) {
	w := newCoverageWorld(t)
	other := w.newMember(t, "other")
	at := w.proj() + "/access"
	person := at + "/" + other.ID.String()
	w.expectErrors(t, []errCase{
		{"read by a viewer", other, "GET", at, "", http.StatusForbidden, "forbidden", "only someone who manages this page can see or change who opens it"},
		{"read by an outsider", w.outsider, "GET", at, "", http.StatusNotFound, "not_found", "page or person not found"},
		{"a level that is none", w.owner, "PUT", person, `{"level":"none"}`, http.StatusBadRequest, "bad_request", "level must be view, edit or manage"},
		{"restricted left out", w.owner, "PATCH", at, `{}`, http.StatusBadRequest, "bad_request", "restricted must be true or false"},
		{"an outsider", w.owner, "PUT", at + "/" + w.outsider.ID.String(), `{"level":"view"}`, http.StatusBadRequest, "grantee_not_member", "a page is shared with members of its workspace"},
	})
	w.must(t, w.owner, "PATCH", at, `{"restricted":true}`, http.StatusOK)
	w.must(t, other, "GET", w.proj(), "", http.StatusNotFound)
	w.must(t, w.owner, "PUT", person, `{"level":"edit"}`, http.StatusOK)
	if p := decodeAs[projectView](t, w.must(t, other, "GET", w.proj(), "", http.StatusOK)); p.Access != "edit" || !p.Restricted {
		t.Errorf("project = %+v, want Edit on a restricted one", p)
	}
	a := decodeAs[pageAccessView](t, w.must(t, w.owner, "GET", at, "", http.StatusOK))
	last := a.People[len(a.People)-1]
	if !a.Restricted || a.Open || last.UserID != other.ID.String() || last.Reason != "grant" || last.Grant == nil || *last.Grant != (pageGrantFields{Level: "edit", Below: true}) {
		t.Errorf("access = %+v, want other last with their own Edit grant", a)
	}
	w.must(t, w.owner, "DELETE", person, "", http.StatusOK)
	w.must(t, other, "GET", w.proj(), "", http.StatusNotFound)
}
