// Package roadmaptime implements PRODUCT.md's time-first rules:
// deadline pressure states (normal → near → high risk → overdue) and
// the Progress view (Now dominant, at most three justified Next, Done
// with its evidence). Pure: callers pass plain values and a clock.
package roadmaptime

import (
	"sort"
	"time"
)

// Pressure states, in the order PRODUCT.md escalates them.
const (
	Normal   = "normal"
	Near     = "near"
	HighRisk = "high_risk"
	Overdue  = "overdue"
)

// NodePressure is a node's deadline pressure: finished work has none, since
// time no longer presses on it.
func NodePressure(status string, deadline, now time.Time) string {
	if Finished(status) {
		return ""
	}
	return Pressure(deadline, now)
}

// Pressure classifies a deadline by the days left where now's location is:
// overdue once its day is over, high risk today and tomorrow, near within a week.
func Pressure(deadline, now time.Time) string {
	if deadline.IsZero() {
		return ""
	}
	switch d := DaysLeft(deadline, now); {
	case d < 0:
		return Overdue
	case d <= 1:
		return HighRisk
	case d <= 7:
		return Near
	default:
		return Normal
	}
}

// Node is the reduced node shape the Progress assembly needs.
type Node struct {
	ID         string
	Title      string
	Status     string
	Deadline   *time.Time
	Leaf       bool
	Acceptance string
	OwnerName  string
	Prd        *Prd
	// WaitsOn: the unfinished nodes this one waits on.
	WaitsOn []Ref
}

// Prd is the PRD section a node comes from. Changed: a commit has changed its
// text since the node was linked.
type Prd struct {
	PrdID   string `json:"prdId"`
	Title   string `json:"title"`
	Section string `json:"section"`
	Changed bool   `json:"changed"`
}

// Ref names a node another waits on.
type Ref struct {
	ID    string `json:"id"`
	Title string `json:"title"`
	// Restricted: the reader cannot open the node, so Title is empty and
	// OwnerName says whom to ask.
	Restricted bool   `json:"restricted,omitempty"`
	OwnerName  string `json:"ownerName,omitempty"`
}

// ProgressItem is one entry in the Progress view.
type ProgressItem struct {
	ID         string     `json:"id"`
	Title      string     `json:"title"`
	Status     string     `json:"status"`
	Deadline   *time.Time `json:"deadline,omitempty"`
	Pressure   string     `json:"pressure,omitempty"`
	Acceptance string     `json:"acceptance,omitempty"`
	OwnerName  string     `json:"ownerName,omitempty"`
	WaitsOn    []Ref      `json:"waitsOn,omitempty"`
	Prd        *Prd       `json:"prd,omitempty"`
}

// Progress is PRODUCT.md's default Roadmap view: Now is dominant,
// Next shows at most three justified (deadlined) items, Done counts
// with its evidence. Work without a deadline cannot enter Now —
// in-progress items missing one are surfaced as NeedsDeadline instead.
// Bands shows the same Now, NeedsDeadline and Next.
type Progress struct {
	Now           []ProgressItem `json:"now"`
	NeedsDeadline []ProgressItem `json:"needsDeadline"`
	Next          []ProgressItem `json:"next"`
	DoneCount     int            `json:"doneCount"`
	// DoneItems lists the finished leaves with their acceptance and owner,
	// so Done answers what was finished and by whom, not only how many.
	DoneItems []ProgressItem `json:"doneItems"`
}

// Assemble builds the Progress view. Now: in-progress nodes with a deadline
// (pressure computed), the earliest first; one with sub-tasks counts, since
// someone started it. Next: pending leaves with deadlines, and any other
// pending node that is late, the ready ones (waiting on nothing unfinished)
// before the waiting ones, each by deadline, first three. Done: the finished
// leaves, listed.
func Assemble(nodes []Node, now time.Time) Progress {
	p := Progress{Now: []ProgressItem{}, NeedsDeadline: []ProgressItem{}, Next: []ProgressItem{}, DoneItems: []ProgressItem{}}
	var pending []Node
	for _, n := range nodes {
		switch {
		case n.Status == "in_progress":
			item := item(n, now)
			if n.Deadline == nil {
				p.NeedsDeadline = append(p.NeedsDeadline, item)
			} else {
				p.Now = append(p.Now, item)
			}
		case n.Status == "pending":
			if n.Deadline != nil && (n.Leaf || Pressure(*n.Deadline, now) == Overdue) {
				pending = append(pending, n)
			}
		case n.Leaf && Finished(n.Status):
			p.DoneCount++
			p.DoneItems = append(p.DoneItems, item(n, now))
		}
	}
	sort.SliceStable(p.Now, func(i, j int) bool { return p.Now[i].Deadline.Before(*p.Now[j].Deadline) })
	sort.SliceStable(pending, func(i, j int) bool {
		if ri, rj := len(pending[i].WaitsOn) == 0, len(pending[j].WaitsOn) == 0; ri != rj {
			return ri
		}
		return pending[i].Deadline.Before(*pending[j].Deadline)
	})
	for i := 0; i < len(pending) && i < 3; i++ {
		p.Next = append(p.Next, item(pending[i], now))
	}
	return p
}

// Glance is what an opened node shows first: Progress's Now, and any other
// unfinished node that is late or due within a week, the earliest first.
func Glance(nodes []Node, now time.Time) []ProgressItem {
	out := []ProgressItem{}
	for _, n := range nodes {
		if n.Deadline == nil || Finished(n.Status) {
			continue
		}
		it := item(n, now)
		if n.Status == "in_progress" || it.Pressure != Normal {
			out = append(out, it)
		}
	}
	sort.SliceStable(out, func(i, j int) bool { return out[i].Deadline.Before(*out[j].Deadline) })
	return out
}

// Finished reports whether a leaf's status is finished work. A validated leaf
// is a finished leaf plus its human confirm; Done and every roll-up count
// both, or finished work would vanish on validate.
func Finished(status string) bool { return status == "done" || status == "validated" }

func item(n Node, now time.Time) ProgressItem {
	it := ProgressItem{ID: n.ID, Title: n.Title, Status: n.Status, Deadline: n.Deadline, Acceptance: n.Acceptance, OwnerName: n.OwnerName, WaitsOn: n.WaitsOn, Prd: n.Prd}
	if n.Deadline != nil {
		// Readers take the date as written, which has to be the UTC one.
		utc := n.Deadline.UTC()
		it.Deadline = &utc
		it.Pressure = NodePressure(n.Status, *n.Deadline, now)
	}
	return it
}
