package api

import (
	"net/http"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

func found(v checkView) []string {
	out := []string{}
	for _, f := range v.Findings {
		s := f.Kind + " " + f.Title
		for _, on := range f.WaitsOn {
			s += " on " + on.Title + on.OwnerName
		}
		out = append(out, s)
	}
	return out
}

func TestTheCheckFindsWhatNeedsAttention(t *testing.T) {
	now := time.Date(2026, 12, 26, 9, 0, 0, 0, time.UTC)
	day := func(n int) *time.Time {
		d := time.Date(2026, 12, 26+n, 12, 0, 0, 0, time.UTC)
		return &d
	}
	ana := uuid.New()
	node := func(title string, parent *store.RoadmapNode, set func(*store.RoadmapNode)) store.RoadmapNode {
		n := store.RoadmapNode{ID: uuid.New(), Title: title, Status: "pending", Leaf: true}
		if parent != nil {
			n.ParentID = &parent.ID
		}
		if set != nil {
			set(&n)
		}
		return n
	}
	root := node("Ship", nil, func(n *store.RoadmapNode) { n.Leaf = false })
	owned := node("Pay", &root, func(n *store.RoadmapNode) { n.Leaf, n.OwnerID, n.OwnerName, n.Deadline = false, &ana, "ana", day(9) })
	late := node("Card", &owned, func(n *store.RoadmapNode) { n.Deadline = day(-1) })
	later := node("Retry", &owned, func(n *store.RoadmapNode) { n.Deadline = day(0) })
	calm := node("Waits in order", &owned, func(n *store.RoadmapNode) { n.Deadline, n.DependsOn = day(5), []uuid.UUID{later.ID} })
	held := node("Held up", &owned, func(n *store.RoadmapNode) { n.DependsOn = []uuid.UUID{late.ID, later.ID} })
	started := node("Started", &owned, func(n *store.RoadmapNode) {
		n.Status, n.HiddenWaits = "in_progress", []store.HiddenTask{{ID: uuid.New(), OwnerName: "leo"}}
	})
	loose := node("Loose", &root, func(n *store.RoadmapNode) { n.Prd = &store.PrdLink{Section: "goals", Changed: true} })
	done := node("Done", &root, func(n *store.RoadmapNode) { n.Status, n.Deadline = "done", day(-9) })
	hidden := uuid.New()
	stray := node("Under a hidden task", nil, func(n *store.RoadmapNode) { n.ParentID = &hidden })
	all := []store.RoadmapNode{root, owned, late, later, calm, held, started, loose, done, stray}

	v := checkRoadmap(all, nil, now)
	want := []string{"late Card", "blocked Held up on Card", "blocked Started on leo", "prd_changed Loose", "undated Loose", "no_owner Loose"}
	if got := found(v); !slices.Equal(got, want) || v.Unfinished != 9 {
		t.Errorf("found %d unfinished and\n%s\nwant\n%s", v.Unfinished, strings.Join(got, "\n"), strings.Join(want, "\n"))
	}
	if got := found(checkRoadmap(all, &owned.ID, now)); !slices.Equal(got, want[:3]) {
		t.Errorf("the branch alone has %v, want %v", got, want[:3])
	}
}

func TestTheCheckReadsARealPlan(t *testing.T) {
	w := newTreeWorld(t)
	w.must(t, w.owner, "PATCH", nodePath(w.card.ID), `{"deadline":"2020-01-01"}`, http.StatusOK)
	path := w.proj() + "/check"
	got := decodeAs[checkView](t, w.must(t, w.member, "GET", path, "", http.StatusOK))
	if want := []string{"late Card", "undated Shipping", "no_owner Shipping"}; !slices.Equal(found(got), want) {
		t.Errorf("the plan has %v, want %v", found(got), want)
	}
	if f := got.Findings[0]; f.InCharge == "" || f.Deadline == nil || *f.Deadline != "2020-01-01" {
		t.Errorf("the late task reads %+v", f)
	}
	agent := routeUser{w.owner.User, agentTokenFor(t, w.owner.ID)}
	branch := decodeAs[checkView](t, w.must(t, agent, "GET", path+"?root="+w.shipping.ID.String(), "", http.StatusOK))
	if want := []string{"undated Shipping", "no_owner Shipping"}; !slices.Equal(found(branch), want) || branch.Unfinished != 1 {
		t.Errorf("the branch has %+v, want %v", branch, want)
	}
	w.must(t, w.owner, "GET", path+"?root="+uuid.NewString(), "", http.StatusNotFound)
}
