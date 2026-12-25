package api

import (
	"net/http"
	"slices"
	"time"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/roadmaptime"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// The roadmap check (docs/architecture/roadmap-tree.md, "Check"): what needs
// attention in a plan, by plain rules over stored facts, so whoever explains
// it (the coach, an agent, a person) has nothing to invent.

// checkKinds is every rule, in the order the findings are listed.
var checkKinds = []string{"late", "blocked", "prd_changed", "undated", "no_owner"}

type checkFinding struct {
	Kind     string  `json:"kind"`
	ID       string  `json:"id"`
	Title    string  `json:"title"`
	Status   string  `json:"status"`
	InCharge string  `json:"inCharge"` // "" when it falls to the project owner
	Deadline *string `json:"deadline"`
	DaysLeft *int    `json:"daysLeft"`
	// WaitsOn is set on a blocked task, Section on one whose PRD text changed.
	WaitsOn []roadmaptime.Ref `json:"waitsOn,omitempty"`
	PrdID   string            `json:"prdId,omitempty"`
	Section string            `json:"section,omitempty"`
}

type checkView struct {
	Unfinished int            `json:"unfinished"`
	Findings   []checkFinding `json:"findings"`
}

// handleRoadmapCheck checks a project's plan, or one branch of it (?root=).
func (s *Server) handleRoadmapCheck(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	root, ok := s.requestRoot(w, r, userID, pid)
	if !ok {
		return
	}
	// The whole plan is read for a branch too: who is in charge and what is
	// waited on may sit outside it.
	nodes, err := s.store.ListRoadmap(r.Context(), userID, pid)
	if err == nil && root != nil && !slices.ContainsFunc(nodes, func(n store.RoadmapNode) bool { return n.ID == *root }) {
		err = store.ErrNotFound
	}
	if err != nil {
		s.writeStoreError(w, "roadmap check", err, errMsgs{
			store.ErrNotFound:  "project or root node not found",
			store.ErrForbidden: "you must be a member of this workspace",
		})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, checkRoadmap(nodes, root, s.now()))
}

func checkRoadmap(nodes []store.RoadmapNode, root *uuid.UUID, now time.Time) checkView {
	byID := make(map[uuid.UUID]store.RoadmapNode, len(nodes))
	for _, n := range nodes {
		byID[n.ID] = n
	}
	out := checkView{Findings: []checkFinding{}}
	for _, n := range nodes {
		line, whole := lineOf(byID, n)
		if roadmaptime.Finished(n.Status) || (root != nil && !slices.ContainsFunc(line, func(a store.RoadmapNode) bool { return a.ID == *root })) {
			continue
		}
		out.Unfinished++
		here := now.In(roadmaptime.Zone(n.Zone))
		f := checkFinding{ID: n.ID.String(), Title: n.Title, Status: n.Status, Deadline: dayString(n.Deadline), DaysLeft: daysLeft(n, here)}
		owner := slices.IndexFunc(line, func(a store.RoadmapNode) bool { return a.OwnerID != nil })
		if owner >= 0 {
			f.InCharge = line[owner].OwnerName
		}
		add := func(kind string, f checkFinding) {
			f.Kind = kind
			out.Findings = append(out.Findings, f)
		}
		if f.DaysLeft != nil && *f.DaysLeft < 0 {
			add("late", f)
		}
		if waits := blockers(byID, n, here); len(waits) > 0 {
			b := f
			b.WaitsOn = waits
			add("blocked", b)
		}
		if n.Prd != nil && n.Prd.Changed {
			c := f
			c.PrdID, c.Section = n.Prd.PrdID.String(), n.Prd.Section
			add("prd_changed", c)
		}
		// Above a task the reader cannot see, a date or a person may be set.
		if !n.Leaf || !whole {
			continue
		}
		if !slices.ContainsFunc(line, func(a store.RoadmapNode) bool { return a.Deadline != nil }) {
			add("undated", f)
		}
		if owner < 0 {
			add("no_owner", f)
		}
	}
	slices.SortStableFunc(out.Findings, func(a, b checkFinding) int {
		if a.Kind == b.Kind && a.Kind == "late" {
			return *a.DaysLeft - *b.DaysLeft
		}
		return slices.Index(checkKinds, a.Kind) - slices.Index(checkKinds, b.Kind)
	})
	return out
}

// lineOf is n and what it hangs from, n first; whole is false when some of it
// is hidden from the reader.
func lineOf(byID map[uuid.UUID]store.RoadmapNode, n store.RoadmapNode) (line []store.RoadmapNode, whole bool) {
	line = append(line, n)
	for n.ParentID != nil {
		up, ok := byID[*n.ParentID]
		if !ok {
			return line, false
		}
		line, n = append(line, up), up
	}
	return line, true
}

// blockers are the unfinished tasks that hold n up: any when n is already in
// progress, else those that are late or due after n itself. Waiting in order
// is a plan, not a problem.
func blockers(byID map[uuid.UUID]store.RoadmapNode, n store.RoadmapNode, here time.Time) []roadmaptime.Ref {
	var out []roadmaptime.Ref
	holds := func(due *time.Time) bool {
		return n.Status == "in_progress" || (due != nil &&
			(roadmaptime.DaysLeft(*due, here) < 0 || (n.Deadline != nil && roadmaptime.Day(*due).After(roadmaptime.Day(*n.Deadline)))))
	}
	for _, id := range n.DependsOn {
		if on, ok := byID[id]; ok && !roadmaptime.Finished(on.Status) && holds(on.Deadline) {
			out = append(out, roadmaptime.Ref{ID: id.String(), Title: on.Title})
		}
	}
	for _, on := range n.HiddenWaits {
		if holds(on.Deadline) {
			out = append(out, roadmaptime.Ref{ID: on.ID.String(), Restricted: true, OwnerName: on.OwnerName})
		}
	}
	return out
}
