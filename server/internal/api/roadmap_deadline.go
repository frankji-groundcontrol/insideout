package api

import (
	"net/http"
	"slices"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/roadmaptime"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// Dates two sides agree on, and one list of everything due
// (docs/architecture/roadmap-tree.md, "Deadlines").

// agreementView is where a date stands; every date in it is a YYYY-MM-DD day.
type agreementView struct {
	ByID   *string `json:"byId,omitempty"`
	By     string  `json:"by,omitempty"`
	Agreed bool    `json:"agreed"`
	// Waits: the other side has yet to agree. MaySet: the caller, who may edit
	// the node, moves the date themselves; else they suggest another.
	Waits  bool `json:"waits"`
	MaySet bool `json:"maySet"`
	// First is the first date the sides agreed on.
	First         *string `json:"first,omitempty"`
	Suggested     *string `json:"suggested,omitempty"`
	SuggestedByID *string `json:"suggestedById,omitempty"`
	SuggestedBy   string  `json:"suggestedBy,omitempty"`
	Note          string  `json:"note,omitempty"`
	// Answer is what waits for the caller: agree, decide, or nothing.
	Answer string `json:"answer,omitempty"`
}

func dayString(t *time.Time) *string {
	if t == nil {
		return nil
	}
	s := t.UTC().Format(time.DateOnly)
	return &s
}

func idString(id *uuid.UUID) *string {
	if id == nil {
		return nil
	}
	s := id.String()
	return &s
}

func agreementResponse(a *store.DeadlineAgreement) *agreementView {
	if a == nil {
		return nil
	}
	return &agreementView{ByID: idString(a.By), By: a.ByName, Agreed: a.Agreed, Waits: a.Waits, MaySet: a.MaySet, First: dayString(a.First),
		Suggested: dayString(a.Suggested), SuggestedByID: idString(a.SuggestedBy), SuggestedBy: a.SuggestedByName,
		Note: a.Note, Answer: a.Answer}
}

// parseDay reads a due date: a YYYY-MM-DD day, or an RFC3339 instant, which
// means the day it was written with whatever its offset. A day is kept as noon
// UTC, so its UTC date is that day.
func parseDay(s string) (time.Time, bool) {
	t, err := time.Parse(time.RFC3339, s)
	if err != nil {
		if t, err = time.Parse(time.DateOnly, s); err != nil {
			return t, false
		}
	} else if t.UTC().Format(time.DateOnly) == t.Format(time.DateOnly) {
		return t, true
	}
	y, m, d := t.Date()
	return time.Date(y, m, d, 12, 0, 0, 0, time.UTC), true
}

type deadlineAnswerRequest struct {
	// Action: agree, suggest, accept or decline.
	Action string `json:"action"`
	// Date is the day being answered, or the one suggested.
	Date string `json:"date"`
	Note string `json:"note"`
}

// handleAnswerDeadline takes one step on a node's date. Agreeing, accepting
// and declining are a person's word, so an agent token may only suggest.
func (s *Server) handleAnswerDeadline(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	nid, ok := pathUUID(w, r, "nid")
	if !ok || s.agentRootRefuses(w, r, &nid) {
		return
	}
	var req deadlineAnswerRequest
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	if !slices.Contains([]string{"agree", "suggest", "accept", "decline"}, req.Action) {
		httpx.WriteError(w, http.StatusBadRequest, "action must be agree, suggest, accept or decline", "", nil)
		return
	}
	if req.Action != "suggest" && isAgentToken(r) {
		writeAgentScopeDenied(w)
		return
	}
	date, ok := parseDay(req.Date)
	if !ok {
		httpx.WriteError(w, http.StatusBadRequest, "date must be the day this is about (YYYY-MM-DD)", "", nil)
		return
	}
	note := strings.TrimSpace(req.Note)
	if (req.Action == "suggest" && note == "") || tooLong(note, 500) {
		httpx.WriteError(w, http.StatusBadRequest, "say why in note (max 500 characters)", "", nil)
		return
	}
	n, err := s.store.AnswerDeadline(r.Context(), userID, nid, store.DeadlineAnswer{Action: req.Action, Date: date, Note: note})
	if err != nil {
		s.writeStoreError(w, "answer deadline", err, errMsgs{
			store.ErrNotFound:  "node not found",
			store.ErrForbidden: "this answer is the other side's to give",
		})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, roadmapNodeResponse(*n, s.now()))
}

type deadlineView struct {
	ID          string         `json:"id"`
	Title       string         `json:"title"`
	Status      string         `json:"status"`
	ProjectID   string         `json:"projectId"`
	ProjectName string         `json:"projectName"`
	WorkspaceID string         `json:"workspaceId"`
	Path        []nodeRefView  `json:"path"`
	InChargeID  *string        `json:"inChargeId,omitempty"`
	InCharge    string         `json:"inCharge,omitempty"`
	Deadline    *string        `json:"deadline,omitempty"`
	DaysLeft    *int           `json:"daysLeft,omitempty"`
	Due         string         `json:"due"`
	Agreement   *agreementView `json:"agreement,omitempty"`
}

// dueGroup is the group a date is listed in: late, soon (today or tomorrow),
// week, later, or none without a date.
func dueGroup(deadline *time.Time, now time.Time) string {
	if deadline == nil {
		return "none"
	}
	return map[string]string{roadmaptime.Overdue: "late", roadmaptime.HighRisk: "soon", roadmaptime.Near: "week",
		roadmaptime.Normal: "later"}[roadmaptime.Pressure(*deadline, now)]
}

// handleListDeadlines lists the unfinished tasks the caller manages, over
// every workspace of theirs, the earliest date first.
func (s *Server) handleListDeadlines(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	q := r.URL.Query()
	var f store.DeadlineFilter
	for key, to := range map[string]**uuid.UUID{"workspace": &f.WorkspaceID, "project": &f.ProjectID, "person": &f.PersonID} {
		v := q.Get(key)
		if key == "person" && v == "me" {
			v = userID.String()
		}
		if v == "" {
			continue
		}
		id, err := uuid.Parse(v)
		if err != nil {
			httpx.WriteError(w, http.StatusBadRequest, key+" must be an id", "", nil)
			return
		}
		*to = &id
	}
	due := q.Get("due")
	if due != "" && !slices.Contains([]string{"late", "soon", "week", "later", "none"}, due) {
		httpx.WriteError(w, http.StatusBadRequest, "due must be late, soon, week, later or none", "", nil)
		return
	}
	items, err := s.store.ListDeadlines(r.Context(), userID, f)
	if err != nil {
		s.writeStoreError(w, "list deadlines", err, errMsgs{store.ErrNotFound: "workspace not found"})
		return
	}
	out := []deadlineView{}
	now := s.now()
	for _, it := range items {
		n := it.Node
		here := now.In(roadmaptime.Zone(n.Zone))
		if due != "" && dueGroup(n.Deadline, here) != due {
			continue
		}
		out = append(out, deadlineResponse(it, here))
	}
	httpx.WriteJSON(w, http.StatusOK, out)
}

// deadlineResponse shows one task as of here, now in its workspace's zone.
func deadlineResponse(it store.DeadlineItem, here time.Time) deadlineView {
	n := it.Node
	v := deadlineView{ID: n.ID.String(), Title: n.Title, Status: n.Status, ProjectID: n.ProjectID.String(), ProjectName: it.ProjectName,
		WorkspaceID: it.WorkspaceID.String(), Path: make([]nodeRefView, len(it.Path)), InChargeID: idString(it.InCharge), InCharge: it.InChargeName,
		Deadline: dayString(n.Deadline), DaysLeft: daysLeft(n, here), Due: dueGroup(n.Deadline, here), Agreement: agreementResponse(n.Agreement)}
	for i, a := range it.Path {
		v.Path[i] = nodeRefResponse(a)
	}
	return v
}

// daysLeft counts to an unfinished node's date from today, where now is.
func daysLeft(n store.RoadmapNode, now time.Time) *int {
	if n.Deadline == nil || roadmaptime.Finished(n.Status) {
		return nil
	}
	d := roadmaptime.DaysLeft(*n.Deadline, now)
	return &d
}
