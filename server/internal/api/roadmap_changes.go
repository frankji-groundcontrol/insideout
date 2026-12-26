package api

import (
	"errors"
	"fmt"
	"net/http"
	"regexp"
	"slices"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// Change lists (docs/architecture/roadmap-tree.md, "Change lists"): the coach
// or an agent hands in what it suggests changing in a plan; a person accepts.

const maxChanges = 40

var changeRef = regexp.MustCompile(`^[A-Za-z0-9_-]{1,20}$`)

// registerPlanningRoutes registers what a project manager works with: the
// check and the change lists.
func (s *Server) registerPlanningRoutes(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/v1/projects/{pid}/check", s.requireAuth(s.handleRoadmapCheck))
	mux.HandleFunc("GET /api/v1/projects/{pid}/changes", s.requireAuth(s.handleListChanges))
	mux.HandleFunc("POST /api/v1/projects/{pid}/changes", s.requireAuth(s.handleProposeChanges))
	mux.HandleFunc("POST /api/v1/changes/{id}/decision", s.requireAuth(s.handleDecideChanges))
	mux.HandleFunc("POST /api/v1/changes/{id}/undo", s.requireAuth(s.handleUndoChanges))
}

type changeListRequest struct {
	Summary string                `json:"summary"`
	Changes []store.RoadmapChange `json:"changes"`
	// ConversationID is the chat with the coach the list came from: what it
	// quotes the person as saying is then looked up there.
	ConversationID *uuid.UUID `json:"conversationId"`
}

type changeView struct {
	store.RoadmapChange
	// Accepted is null until the list is decided.
	Accepted *bool   `json:"accepted"`
	Made     *string `json:"made,omitempty"`
}

type changeListView struct {
	ID        string       `json:"id"`
	ProjectID string       `json:"projectId"`
	Summary   string       `json:"summary"`
	State     string       `json:"state"` // open, accepted, rejected or undone
	CreatedAt string       `json:"createdAt"`
	DecidedAt *string      `json:"decidedAt"`
	Changes   []changeView `json:"changes"`
	// Titles names the tasks the changes are about, by id.
	Titles map[string]string `json:"titles"`
	// People names those the changes put in charge, by id.
	People map[string]string `json:"people"`
}

func changeListResponse(l store.RoadmapChangeList) changeListView {
	v := changeListView{ID: l.ID.String(), ProjectID: l.ProjectID.String(), Summary: l.Summary, State: "open",
		CreatedAt: l.CreatedAt.UTC().Format(time.RFC3339), DecidedAt: rfc3339(l.DecidedAt), Changes: make([]changeView, len(l.Changes)), Titles: l.Titles, People: l.People}
	for i, c := range l.Changes {
		v.Changes[i] = changeView{RoadmapChange: c.RoadmapChange, Made: idString(c.Made)}
		if l.DecidedAt != nil {
			v.Changes[i].Accepted = &c.Accepted
		}
	}
	switch {
	case l.UndoneAt != nil:
		v.State = "undone"
	case l.DecidedAt == nil:
	case slices.ContainsFunc(l.Changes, func(c store.ListedChange) bool { return c.Accepted }):
		v.State = "accepted"
	default:
		v.State = "rejected"
	}
	return v
}

// handleProposeChanges stores a list for the caller to decide on, once the
// server has made sure they could make every change in it.
func (s *Server) handleProposeChanges(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	var req changeListRequest
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body: "+err.Error(), "", nil)
		return
	}
	req.Summary = strings.TrimSpace(req.Summary)
	if len(req.Changes) == 0 || len(req.Changes) > maxChanges || tooLong(req.Summary, 500) {
		httpx.WriteError(w, http.StatusBadRequest, fmt.Sprintf("a list holds 1 to %d changes and a summary of at most 500 characters", maxChanges), "", nil)
		return
	}
	refs := map[string]bool{}
	for i := range req.Changes {
		if problem := cleanChange(&req.Changes[i], refs); problem != "" {
			httpx.WriteError(w, http.StatusBadRequest, fmt.Sprintf("change %d: %s", i+1, problem), "", nil)
			return
		}
	}
	if s.agentRootRefuses(w, r, changedNodes(req.Changes)...) {
		return
	}
	l, err := s.store.ProposeRoadmapChanges(r.Context(), userID, pid, req.ConversationID, req.Summary, req.Changes)
	s.writeChangeList(w, "propose changes", http.StatusCreated, l, err)
}

// cleanChange trims a change and says what is wrong with its form; refs are the
// names earlier changes gave the tasks they add.
func cleanChange(c *store.RoadmapChange, refs map[string]bool) string {
	for _, text := range []*string{c.Title, c.Description, c.Acceptance, c.Deadline, &c.Reason, &c.Source.Quote} {
		if text != nil {
			*text = strings.TrimSpace(*text)
		}
	}
	edits := c.Title != nil || c.Description != nil || c.Acceptance != nil || c.Deadline != nil || c.OwnerID != nil || c.PrdSection != nil || c.Status != nil
	switch {
	case !slices.Contains([]string{"add", "edit", "move", "wait", "unwait", "remove"}, c.Action):
		return "action must be add, edit, move, wait, unwait or remove"
	case c.Reason == "" || tooLong(c.Reason, 500):
		return "reason is required (max 500 characters)"
	case tooLong(c.Source.Quote, 1000):
		return "a quote is at most 1000 characters"
	case c.Action == "add" && c.Title == nil:
		return "an added task needs a title"
	case c.Title != nil && (*c.Title == "" || tooLong(*c.Title, 200)):
		return "title must be 1 to 200 characters"
	case (c.Description != nil && tooLong(*c.Description, 2000)) || (c.Acceptance != nil && tooLong(*c.Acceptance, 2000)):
		return "description and acceptance are at most 2000 characters"
	case c.Action != "add" && c.TaskID == "":
		return "taskId says which task to change"
	case c.Action == "edit" && !edits:
		return "an edit needs at least one of title, description, acceptance, deadline, ownerId, status or prdSection"
	case c.Status != nil && (c.Action != "edit" || !slices.Contains([]string{"pending", "in_progress", "done"}, *c.Status)):
		return "status goes with an edit and must be pending, in_progress or done"
	case c.Action != "add" && c.Action != "edit" && edits:
		return c.Action + " changes no text, date, person or status; use an edit for those"
	case (c.Action == "wait" || c.Action == "unwait") && c.OnID == "":
		return "onId says which task it waits on"
	case c.PrdID != nil && c.PrdSection == nil:
		return "prdId goes with prdSection"
	}
	if c.Deadline != nil && *c.Deadline != "" {
		day, ok := parseDay(*c.Deadline)
		if !ok {
			return `deadline must be YYYY-MM-DD (or "" to clear)`
		}
		*c.Deadline = day.UTC().Format(time.DateOnly)
	}
	for _, id := range []*string{c.OwnerID, c.PrdID} {
		if id != nil && *id != "" && uuid.Validate(*id) != nil {
			return "ownerId and prdId must be ids"
		}
	}
	for _, id := range []string{c.TaskID, c.ParentID, c.OnID} {
		if id != "" && !refs[id] && uuid.Validate(id) != nil {
			return fmt.Sprintf("%q is neither a task id nor the ref of a task added earlier in the list", id)
		}
	}
	if c.Ref != "" {
		if c.Action != "add" || refs[c.Ref] || !changeRef.MatchString(c.Ref) {
			return "ref names an added task, once, in at most 20 letters, digits, - or _"
		}
		refs[c.Ref] = true
	}
	return ""
}

// changedNodes are the existing nodes the changes write or write under, for a
// token confined to a subtree; nil stands for the top of the plan.
func changedNodes(changes []store.RoadmapChange) []*uuid.UUID {
	var out []*uuid.UUID
	for _, c := range changes {
		if (c.Action == "add" || c.Action == "move") && c.ParentID == "" {
			out = append(out, nil)
		}
		for _, v := range []string{c.TaskID, c.ParentID, c.OnID} {
			if id, err := uuid.Parse(v); err == nil {
				out = append(out, &id)
			}
		}
	}
	return out
}

func (s *Server) handleListChanges(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	lists, err := s.store.ListRoadmapChanges(r.Context(), userID, pid)
	if err != nil {
		s.writeStoreError(w, "list changes", err, errMsgs{store.ErrNotFound: "project not found"})
		return
	}
	out := make([]changeListView, len(lists))
	for i, l := range lists {
		out[i] = changeListResponse(l)
	}
	httpx.WriteJSON(w, http.StatusOK, out)
}

// handleDecideChanges makes the changes the person ticked, by their place in
// the list from 0, all of them or none; an empty accept turns the list down.
func (s *Server) handleDecideChanges(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	id, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	var req struct {
		Accept []int `json:"accept"`
	}
	if err := httpx.DecodeJSON(r, &req); err != nil || req.Accept == nil {
		httpx.WriteError(w, http.StatusBadRequest, "accept must be a list of places in the change list, from 0", "", nil)
		return
	}
	l, err := s.store.DecideRoadmapChanges(r.Context(), userID, id, req.Accept)
	s.writeChangeList(w, "decide changes", http.StatusOK, l, err)
}

func (s *Server) handleUndoChanges(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	id, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	l, err := s.store.UndoRoadmapChanges(r.Context(), userID, id)
	s.writeChangeList(w, "undo changes", http.StatusOK, l, err)
}

// writeChangeList answers with the list, or with every change that cannot be
// made and why, so all of them can be put right at once.
func (s *Server) writeChangeList(w http.ResponseWriter, op string, status int, l *store.RoadmapChangeList, err error) {
	var problems store.ChangeProblems
	switch {
	case err == nil:
		httpx.WriteJSON(w, status, changeListResponse(*l))
	case errors.As(err, &problems):
		out := make([]map[string]any, len(problems))
		for i, p := range problems {
			e, known := storeErrorFor(p.Err)
			if !known {
				s.log.Error(op, "error", p.Err)
			}
			if e.code == "" {
				e.code = strings.ToLower(strings.ReplaceAll(http.StatusText(e.status), " ", "_"))
			}
			out[i] = map[string]any{"change": p.Change, "code": e.code, "error": e.msg}
		}
		httpx.WriteError(w, http.StatusConflict, fmt.Sprintf("change %d: %s", problems[0].Change+1, out[0]["error"]), "changes_refused", map[string]any{"problems": out})
	default:
		s.writeStoreError(w, op, err, errMsgs{store.ErrNotFound: "no such project or change list"})
	}
}
