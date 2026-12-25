package api

import (
	"net/http"
	"strings"
	"testing"

	"github.com/google/uuid"
)

// PRD links (docs/architecture/roadmap-tree.md) on real PostgreSQL.

func (w *routeWorld) commitGoals(t *testing.T, prd, goals string) {
	t.Helper()
	if code, body := w.saveSections(t, prd, map[string]string{"goals": goals}); code != http.StatusOK {
		t.Fatalf("save goals: %d %s", code, body)
	}
	w.must(t, w.owner, "POST", "/api/v1/prds/"+prd+"/commit", `{"name":"v","primaryAudience":"decision"}`, http.StatusCreated)
}

func TestALinkedTaskFollowsItsPrdSection(t *testing.T) {
	w := newRouteWorld(t)
	prd, _ := w.convertedPrd(t, w.owner, "Parser")
	node := "/api/v1/roadmap/" + w.roadmapNode(t, "Parse quotes")
	link := func(as routeUser, body string, want int) *prdLinkView {
		t.Helper()
		return decodeAs[roadmapNodeView](t, w.must(t, as, "PATCH", node, body, want)).Prd
	}
	text := func() prdLinkTextView {
		t.Helper()
		return decodeAs[prdLinkTextView](t, w.must(t, w.owner, "GET", node+"/prd", "", http.StatusOK))
	}

	w.must(t, w.owner, "GET", node+"/prd", "", http.StatusNotFound) // not linked yet
	link(w.owner, `{"prdId":"`+prd+`"}`, http.StatusBadRequest)
	link(w.owner, `{"prdSection":"goals"}`, http.StatusBadRequest) // no PRD built this project
	link(w.owner, `{"prdSection":"gaols","prdId":"`+prd+`"}`, http.StatusBadRequest)
	link(w.owner, `{"prdSection":"goals","prdId":"`+uuid.NewString()+`"}`, http.StatusBadRequest)
	goals := `{"prdSection":"goals","prdId":"` + prd + `"}`
	if got := link(w.owner, goals, http.StatusOK); got == nil || got.PrdID != prd || got.Title != "Parser" || got.Section != "goals" || got.Changed {
		t.Fatalf("link = %+v, want Parser's goals, unchanged", got)
	}

	// Its drafted steps come from the same section, and Progress carries the mark.
	steps := decodeAs[[]roadmapNodeView](t, w.must(t, w.owner, "POST", node+"/expand/confirm", `{"children":[{"title":"Split lines"}]}`, http.StatusCreated))
	if len(steps) != 1 || steps[0].Prd == nil || steps[0].Prd.Section != "goals" {
		t.Fatalf("steps = %+v, want one from goals", steps)
	}
	w.must(t, w.owner, "PATCH", "/api/v1/roadmap/"+steps[0].ID, `{"status":"in_progress"}`, http.StatusOK)
	progress := w.must(t, w.owner, "GET", w.proj()+"/roadmap/progress", "", http.StatusOK)
	if !strings.Contains(string(progress), `"prd":{"prdId":"`+prd+`","title":"Parser","section":"goals","changed":false}`) {
		t.Fatalf("progress = %s, want the PRD link", progress)
	}
	w.must(t, w.owner, "DELETE", "/api/v1/roadmap/"+steps[0].ID, "", http.StatusOK)

	// Linked before any commit: the first one is what was seen, the next is a change.
	w.commitGoals(t, prd, "Fast")
	if got := text(); got.Changed || got.Text != "Fast" || got.Before != nil {
		t.Fatalf("after the first commit = %+v, want its text, unchanged", got)
	}
	if code, _ := w.saveSections(t, prd, map[string]string{"goals": "Draft"}); code != http.StatusOK {
		t.Fatal("save")
	}
	if got := text(); got.Text != "Fast" {
		t.Fatalf("text = %q, want the committed one, not the draft", got.Text)
	}
	w.commitGoals(t, prd, "Fast and exact")
	if got := text(); !got.Changed || got.Text != "Fast and exact" || got.Before == nil || *got.Before != "Fast" {
		t.Fatalf("after a change = %+v, want both texts", got)
	}
	tasks := decodeAs[[]prdTaskView](t, w.must(t, w.member, "GET", "/api/v1/prds/"+prd+"/tasks", "", http.StatusOK))
	if len(tasks) != 1 || tasks[0].Title != "Parse quotes" || !tasks[0].Changed || tasks[0].Section != "goals" {
		t.Fatalf("prd tasks = %+v, want the one changed task", tasks)
	}
	// The section alone keeps the PRD and marks the text as checked.
	if got := link(w.owner, `{"prdSection":"goals"}`, http.StatusOK); got == nil || got.Changed {
		t.Fatalf("checked = %+v, want unchanged", got)
	}

	// Someone who may not open the PRD sees no link and cannot make one.
	w.must(t, w.owner, "PATCH", "/api/v1/prds/"+prd+"/access", `{"restricted":true}`, http.StatusOK)
	seen := decodeAs[roadmapNodeReadView](t, w.must(t, w.member, "GET", node, "", http.StatusOK))
	if seen.Node.Prd != nil {
		t.Fatalf("a member who cannot open the PRD sees %+v", seen.Node.Prd)
	}
	w.must(t, w.member, "GET", node+"/prd", "", http.StatusNotFound)
	w.must(t, w.member, "GET", "/api/v1/prds/"+prd+"/tasks", "", http.StatusNotFound)
	own := decodeAs[roadmapNodeView](t, w.must(t, w.owner, "POST", w.proj()+"/roadmap", `{"title":"Theirs"}`, http.StatusCreated)).ID
	w.must(t, w.owner, "PATCH", "/api/v1/roadmap/"+own, `{"ownerId":"`+w.member.ID.String()+`"}`, http.StatusOK)
	w.must(t, w.member, "PATCH", "/api/v1/roadmap/"+own, goals, http.StatusBadRequest)

	if got := link(w.owner, `{"prdSection":""}`, http.StatusOK); got != nil {
		t.Fatalf("unlinked = %+v, want none", got)
	}
}

func TestABuiltRoadmapIsLinkedToItsPrd(t *testing.T) {
	w := newBuildWorld(t)
	prd := w.ownerPrd(t, false).String()
	w.commitGoals(t, prd, "Fast")
	for _, s := range []string{"reviewing", "approved"} {
		w.must(t, w.owner, "POST", "/api/v1/prds/"+prd+"/status", `{"status":"`+s+`"}`, http.StatusOK)
	}
	draft := w.must(t, w.owner, "POST", "/api/v1/prds/"+prd+"/build", "", http.StatusOK)
	w.must(t, w.owner, "POST", "/api/v1/prds/"+prd+"/build/confirm", draft, http.StatusCreated)
	for _, task := range decodeAs[[]prdTaskView](t, w.must(t, w.owner, "GET", "/api/v1/prds/"+prd+"/tasks", "", http.StatusOK)) {
		if task.Section == "goals" && !task.Changed {
			// A built project's tasks need no prdId.
			got := decodeAs[roadmapNodeView](t, w.must(t, w.owner, "PATCH", "/api/v1/roadmap/"+task.ID, `{"prdSection":"users"}`, http.StatusOK))
			if got.Prd == nil || got.Prd.PrdID != prd || got.Prd.Section != "users" {
				t.Fatalf("relinked = %+v", got.Prd)
			}
			return
		}
	}
	t.Fatal("the branch drafted from the goals is not linked to them")
}
