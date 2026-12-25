package api

import (
	"encoding/json"
	"fmt"
	"net/http"
	"slices"
	"strings"
	"testing"

	"github.com/google/uuid"
)

// Change lists on real PostgreSQL: what is refused when one is handed in, a
// decision that lands whole or not at all, and undo.

const said = `"reason":"asked for","source":{"kind":"said","quote":"please"}`

func (w *treeWorld) changes(t *testing.T, as routeUser, want int, changes ...string) string {
	t.Helper()
	return w.must(t, as, "POST", w.proj()+"/changes", `{"summary":"Plan it","changes":[`+strings.Join(changes, ",")+`]}`, want)
}

// problemsOf is each problem of a refused list as "place code".
func problemsOf(t *testing.T, body string) []string {
	t.Helper()
	var out []string
	for _, p := range decodeAs[struct {
		Problems []struct {
			Change int
			Code   string
		}
	}](t, body).Problems {
		out = append(out, fmt.Sprintf("%d %s", p.Change, p.Code))
	}
	return out
}

// plan is the tree as "Parent/Title" lines, with each task's date and links.
func (w *treeWorld) plan(t *testing.T) []string {
	t.Helper()
	nodes := decodeAs[[]roadmapNodeView](t, w.must(t, w.owner, "GET", w.proj()+"/roadmap", "", http.StatusOK))
	title := map[string]string{}
	for _, n := range nodes {
		title[n.ID] = n.Title
	}
	var out []string
	for _, n := range nodes {
		s := n.Title
		if n.ParentID != nil {
			s = title[*n.ParentID] + "/" + s
		}
		if n.Deadline != nil {
			s += " " + (*n.Deadline)[:10]
		}
		if n.OwnerName != "" {
			s += " @"
		}
		for _, on := range n.DependsOn {
			s += " after " + title[on]
		}
		out = append(out, s)
	}
	slices.Sort(out)
	return out
}

func TestAListOfChangesLandsWholeAndComesBack(t *testing.T) {
	w := newTreeWorld(t)
	before := w.plan(t)
	agent := routeUser{w.owner.User, agentTokenFor(t, w.owner.ID)}
	list := decodeAs[changeListView](t, w.changes(t, agent, http.StatusCreated,
		`{"action":"add","ref":"labels","parentId":"`+w.shipping.ID.String()+`","title":"Labels","acceptance":"One prints","deadline":"2027-01-04","ownerId":"`+w.member.ID.String()+`",`+said+`}`,
		`{"action":"add","parentId":"labels","title":"Printer",`+said+`}`,
		`{"action":"edit","taskId":"`+w.card.ID.String()+`","title":"Cards","deadline":"2027-01-02",`+said+`}`,
		`{"action":"move","taskId":"`+w.card.ID.String()+`","parentId":"`+w.shipping.ID.String()+`",`+said+`}`,
		`{"action":"wait","taskId":"labels","onId":"`+w.card.ID.String()+`",`+said+`}`,
		`{"action":"add","title":"Party",`+said+`}`))
	if got := w.plan(t); !slices.Equal(got, before) {
		t.Fatalf("handing a list in changed the plan: %v", got)
	}
	if list.State != "open" || list.Titles[w.card.ID.String()] != "Card" {
		t.Errorf("the new list reads %+v", list)
	}

	path := "/api/v1/changes/" + list.ID
	w.must(t, agent, "POST", path+"/decision", `{"accept":[0]}`, http.StatusForbidden)
	w.must(t, w.member, "POST", path+"/decision", `{"accept":[0]}`, http.StatusNotFound)
	if got := problemsOf(t, w.must(t, w.owner, "POST", path+"/decision", `{"accept":[1,2]}`, http.StatusConflict)); !slices.Equal(got, []string{"1 change_ref"}) {
		t.Errorf("a sub-task without its parent is refused as %v", got)
	}
	if got := w.plan(t); !slices.Equal(got, before) {
		t.Fatalf("a refused decision changed the plan: %v", got)
	}

	done := decodeAs[changeListView](t, w.must(t, w.owner, "POST", path+"/decision", `{"accept":[0,1,2,3,4]}`, http.StatusOK))
	want := []string{"Labels/Printer", "Root", "Root/Payments @", "Root/Shipping", "Shipping/Cards 2027-01-02", "Shipping/Labels 2027-01-04 @ after Cards"}
	if got := w.plan(t); !slices.Equal(got, want) {
		t.Fatalf("the plan is\n%s\nwant\n%s", strings.Join(got, "\n"), strings.Join(want, "\n"))
	}
	if done.State != "accepted" || *done.Changes[5].Accepted || done.Changes[0].Made == nil {
		t.Errorf("the decided list reads %+v", done)
	}
	w.must(t, w.owner, "POST", path+"/decision", `{"accept":[5]}`, http.StatusConflict)

	w.must(t, w.owner, "POST", path+"/undo", "", http.StatusOK)
	if got := w.plan(t); !slices.Equal(got, before) {
		t.Fatalf("after undo the plan is %v, want %v", got, before)
	}
	w.must(t, w.owner, "POST", path+"/undo", "", http.StatusConflict)
	lists := decodeAs[[]changeListView](t, w.must(t, w.owner, "GET", w.proj()+"/changes", "", http.StatusOK))
	if len(lists) != 1 || lists[0].State != "undone" {
		t.Errorf("the owner's lists read %+v", lists)
	}
	if others := decodeAs[[]changeListView](t, w.must(t, w.member, "GET", w.proj()+"/changes", "", http.StatusOK)); len(others) != 0 {
		t.Errorf("someone else reads the list: %+v", others)
	}
}

func TestAListIsRefusedWhereThePersonCouldNotDoIt(t *testing.T) {
	w := newTreeWorld(t)
	card, shipping := w.card.ID.String(), w.shipping.ID.String()
	got := problemsOf(t, w.changes(t, w.member, http.StatusConflict,
		`{"action":"edit","taskId":"`+shipping+`","title":"Mine",`+said+`}`,
		`{"action":"edit","taskId":"`+card+`","title":"Cards",`+said+`}`,
		`{"action":"edit","taskId":"`+card+`","title":"Cards",`+said+`}`,
		`{"action":"edit","taskId":"`+uuid.NewString()+`","title":"Ghost",`+said+`}`,
		`{"action":"edit","taskId":"`+card+`","title":"X","reason":"r","source":{"kind":"said"}}`,
		`{"action":"edit","taskId":"`+card+`","title":"X","reason":"r","source":{"kind":"prd","section":"goals","quote":"made up"}}`,
		`{"action":"wait","taskId":"`+card+`","onId":"`+w.payments.ID.String()+`",`+said+`}`))
	want := []string{"0 forbidden", "2 change_nothing", "3 not_found", "4 change_source", "5 change_source", "6 dependency_in_tree"}
	for i, g := range got {
		got[i] = strings.TrimSuffix(g, " ")
	}
	if !slices.Equal(got, want) {
		t.Errorf("refused %q, want %q", got, want)
	}
	w.changes(t, w.member, http.StatusBadRequest, `{"action":"add","title":"X","source":{"kind":"said","quote":"q"}}`)
	w.changes(t, w.member, http.StatusBadRequest, `{"action":"add","parentId":"later","title":"X",`+said+`}`)
}

func TestAChangeQuotesThePrd(t *testing.T) {
	w := newTreeWorld(t)
	prd, _ := w.convertedPrd(t, w.owner, "Refunds")
	w.must(t, w.owner, "PATCH", "/api/v1/prds/"+prd, `{"title":"Refunds","sections":{"goals":"**Nine in ten** refunds\nland within a day."}}`, http.StatusOK)
	change := func(quote string) string {
		q, _ := json.Marshal(quote)
		return `{"action":"edit","taskId":"` + w.card.ID.String() + `","acceptance":"A refund lands in a day","prdId":"` + prd + `","prdSection":"goals","reason":"the goal says so",` +
			`"source":{"kind":"prd","prdId":"` + prd + `","section":"goals","quote":` + string(q) + `}}`
	}
	w.changes(t, w.owner, http.StatusConflict, change("nine in ten refunds land within an hour"))
	w.changes(t, w.owner, http.StatusCreated, change("nine in ten refunds land within a day"))
}

func TestAListGoesStaleWhenTheTaskChanges(t *testing.T) {
	w := newTreeWorld(t)
	card := w.card.ID.String()
	list := decodeAs[changeListView](t, w.changes(t, w.owner, http.StatusCreated,
		`{"action":"edit","taskId":"`+card+`","title":"Cards",`+said+`}`, `{"action":"add","ref":"n","title":"New",`+said+`}`))
	path := "/api/v1/changes/" + list.ID
	w.must(t, w.owner, "PATCH", nodePath(w.card.ID), `{"acceptance":"It pays"}`, http.StatusOK)
	if got := problemsOf(t, w.must(t, w.owner, "POST", path+"/decision", `{"accept":[0,1]}`, http.StatusConflict)); !slices.Equal(got, []string{"0 change_stale"}) {
		t.Errorf("a changed task is refused as %v", got)
	}
	done := decodeAs[changeListView](t, w.must(t, w.owner, "POST", path+"/decision", `{"accept":[1]}`, http.StatusOK))
	// Work gathered below what the list made: undo would take it along.
	w.must(t, w.owner, "POST", w.proj()+"/roadmap", `{"title":"Below","parentId":"`+*done.Changes[1].Made+`"}`, http.StatusCreated)
	w.must(t, w.owner, "POST", path+"/undo", "", http.StatusConflict)

	none := decodeAs[changeListView](t, w.changes(t, w.owner, http.StatusCreated, `{"action":"add","title":"No",`+said+`}`))
	if got := decodeAs[changeListView](t, w.must(t, w.owner, "POST", "/api/v1/changes/"+none.ID+"/decision", `{"accept":[]}`, http.StatusOK)); got.State != "rejected" {
		t.Errorf("a list with nothing accepted is %s", got.State)
	}
}
