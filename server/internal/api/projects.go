package api

import (
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
	"github.com/google/uuid"
)

func (s *Server) registerProjectRoutes(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/v1/workspaces/{id}/projects", s.requireAuth(s.handleListProjects))
	mux.HandleFunc("POST /api/v1/workspaces/{id}/projects", s.requireAuth(s.handleCreateProject))
	mux.HandleFunc("GET /api/v1/projects/{pid}", s.requireAuth(s.handleGetProject))
	mux.HandleFunc("PATCH /api/v1/projects/{pid}", s.requireAuth(s.handleUpdateProject))
	mux.HandleFunc("DELETE /api/v1/projects/{pid}", s.requireAuth(s.handleDeleteProject))
	mux.HandleFunc("GET /api/v1/projects/{pid}/updates", s.requireAuth(s.handleListProjectUpdates))
	mux.HandleFunc("POST /api/v1/projects/{pid}/updates", s.requireAuth(s.handleAddProjectUpdate))
	mux.HandleFunc("PATCH /api/v1/updates/{uid}", s.requireAuth(s.handleEditProjectUpdate))
	mux.HandleFunc("DELETE /api/v1/updates/{uid}", s.requireAuth(s.handleDeleteProjectUpdate))
}

type projectView struct {
	ID                  string  `json:"id"`
	WorkspaceID         string  `json:"workspaceId"`
	Title               string  `json:"title"`
	Description         string  `json:"description"`
	OwnerID             *string `json:"ownerId"`
	Status              string  `json:"status"`
	RepoURL             string  `json:"repoUrl"`
	CreatedAt           string  `json:"createdAt"`
	Flagged             bool    `json:"flagged"`
	LatestUpdateKind    *string `json:"latestUpdateKind,omitempty"`
	LatestUpdateContent *string `json:"latestUpdateContent,omitempty"`
	LatestUpdateAt      *string `json:"latestUpdateAt,omitempty"`
	LatestUpdateAuthor  *string `json:"latestUpdateAuthor,omitempty"`
	// CanWritePlan: the caller may change the plan itself (add a root node,
	// rebuild), so the web offers root-level "New item" only then.
	CanWritePlan bool `json:"canWritePlan"`
	// PrdID is the PRD the project was built from, null for a project made
	// by hand (rv5-PARB-03).
	PrdID *string `json:"prdId"`
	// Access is the caller's level: view, edit or manage, or none when they
	// only hold a task or PRD inside, and the title is all they get.
	// Restricted: only named people open it, not the whole workspace.
	Access     string `json:"access"`
	Restricted bool   `json:"restricted"`
}

// quietAfter is the board's quiet-project threshold (FEAT-01): an active
// or planning project not heard from for more than 14 days — via its
// latest update, or its creation when it never got one — is flagged.
const quietAfter = 14 * 24 * time.Hour

func projectQuietFlagged(p store.ProjectWithLatest, now time.Time) bool {
	switch p.Status {
	case "active", "planning":
	default:
		return false
	}
	last := p.CreatedAt
	if p.LatestUpdateAt != nil {
		last = *p.LatestUpdateAt
	}
	return now.Sub(last) > quietAfter
}

// boardPreviewRunes bounds the latest-update note the board list carries: a
// card renders one ellipsized line, so the full text (up to
// maxUpdateContentRunes) stays in the updates feed.
const boardPreviewRunes = 200

// previewRunes cuts a note to boardPreviewRunes runes plus an ellipsis,
// counting runes so multibyte text is never split mid-character.
func previewRunes(s *string) *string {
	if s == nil {
		return nil
	}
	n := 0
	for i := range *s {
		if n == boardPreviewRunes {
			cut := (*s)[:i] + "…"
			return &cut
		}
		n++
	}
	return s
}

// projectResponse takes the instant to judge quietness against; handlers pass
// s.now() so the view never reads the wall clock itself (L1).
func projectResponse(p store.ProjectWithLatest, now time.Time) projectView {
	v := projectView{
		ID: p.ID.String(), WorkspaceID: p.WorkspaceID.String(), Title: p.Title, Description: p.Description,
		Status: p.Status, RepoURL: p.RepoURL, CreatedAt: p.CreatedAt.Format(timeLayout),
		Flagged:             projectQuietFlagged(p, now),
		LatestUpdateKind:    p.LatestUpdateKind,
		LatestUpdateContent: previewRunes(p.LatestUpdateContent),
		LatestUpdateAuthor:  p.LatestUpdateAuthor,
		CanWritePlan:        p.CanWritePlan,
		PrdID:               uuidString(p.PrdID),
		Access:              p.Access.String(),
		Restricted:          p.Restricted,
	}
	if p.OwnerID != nil {
		id := p.OwnerID.String()
		v.OwnerID = &id
	}
	if p.LatestUpdateAt != nil {
		t := p.LatestUpdateAt.Format(timeLayout)
		v.LatestUpdateAt = &t
	}
	return v
}

const timeLayout = "2006-01-02T15:04:05Z07:00"

func (s *Server) handleListProjects(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	wsID, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	// Membership pre-check, kept on purpose: a non-member gets 404, not an empty list.
	if _, err := s.store.GetMembership(r.Context(), wsID, userID); errors.Is(err, store.ErrNotFound) {
		httpx.WriteError(w, http.StatusNotFound, "workspace not found", "", nil)
		return
	} else if err != nil {
		s.writeStoreError(w, "get membership", err, nil)
		return
	}

	list, err := s.store.ListProjectsForWorkspace(r.Context(), userID, wsID)
	if err != nil {
		s.writeStoreError(w, "list projects", err, nil)
		return
	}
	now := s.now()
	views := make([]projectView, len(list))
	for i, p := range list {
		views[i] = projectResponse(p, now)
	}
	httpx.WriteJSON(w, http.StatusOK, views)
}

type createProjectRequest struct {
	Title       string `json:"title"`
	Description string `json:"description"`
}

func (s *Server) handleCreateProject(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	wsID, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	var req createProjectRequest
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	req.Title = strings.TrimSpace(req.Title)
	if req.Title == "" || tooLong(req.Title, 200) {
		httpx.WriteError(w, http.StatusBadRequest, "title is required (max 200 characters)", "", nil)
		return
	}
	if refuseTooLong(w, "description", req.Description) {
		return
	}

	p, err := s.store.CreateProject(r.Context(), userID, wsID, req.Title, req.Description)
	if err != nil {
		s.writeStoreError(w, "create project", err, errMsgs{store.ErrForbidden: "you must be a member of this workspace"})
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, projectResponse(store.ProjectWithLatest{Project: *p}, s.now()))
}

func (s *Server) handleGetProject(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	p, err := s.store.GetProjectForMember(r.Context(), pid, userID)
	if err != nil {
		s.writeStoreError(w, "get project", err, errMsgs{store.ErrNotFound: "project not found"})
		return
	}

	// Embed only the newest page; nextCursor reads the rest from
	// GET /projects/{pid}/updates?before= (rv5-PARB-07).
	updates, nextCursor, err := s.updatesPage(r.Context(), userID, pid, store.ProjectUpdatesPageSize, nil, store.UpdateFilter{})
	if err != nil {
		s.writeStoreError(w, "list project updates", err, nil)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, struct {
		projectView
		Updates    []projectUpdateView `json:"updates"`
		NextCursor *string             `json:"nextCursor"`
	}{projectResponse(store.ProjectWithLatest{Project: *p}, s.now()), updates, nextCursor})
}

type updateProjectRequest struct {
	Title       string `json:"title"`
	Description string `json:"description"`
	Status      string `json:"status"`
	// OwnerID is the raw value so an omitted key (nil) stays distinct from
	// null. Absent keeps the owner; null and "" clear it.
	OwnerID json.RawMessage `json:"ownerId"`
}

var validProjectStatuses = map[string]bool{"planning": true, "active": true, "paused": true, "done": true, "archived": true}

func (s *Server) handleUpdateProject(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	var req updateProjectRequest
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	// An owner change is a human decision (owner decision 4), as on PATCH /roadmap.
	if req.OwnerID != nil && isAgentToken(r) {
		writeAgentScopeDenied(w)
		return
	}
	req.Title = strings.TrimSpace(req.Title)
	if req.Title == "" || tooLong(req.Title, 200) {
		httpx.WriteError(w, http.StatusBadRequest, "title is required (max 200 characters)", "", nil)
		return
	}
	if refuseTooLong(w, "description", req.Description) {
		return
	}
	if !validProjectStatuses[req.Status] {
		httpx.WriteError(w, http.StatusBadRequest, "status must be planning, active, paused, done or archived", "", nil)
		return
	}
	ownerID, clearOwner, ok := projectOwnerFromJSON(w, req.OwnerID)
	if !ok {
		return
	}

	p, err := s.store.UpdateProject(r.Context(), userID, pid, store.ProjectUpdateFields{
		Title: req.Title, Description: req.Description, Status: req.Status, OwnerID: ownerID, ClearOwner: clearOwner,
	})
	if err != nil {
		s.writeStoreError(w, "update project", err, errMsgs{
			store.ErrNotFound:           "project not found",
			store.ErrValidation:         "ownerId must be a member of this workspace",
			store.ErrHandoverNeedsAdmin: "only a workspace admin can give the project to someone else or leave it without an owner",
			store.ErrForbidden:          "you need Edit access to this project",
		})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, projectResponse(store.ProjectWithLatest{Project: *p}, s.now()))
}

func (s *Server) handleDeleteProject(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	err := s.store.DeleteProject(r.Context(), userID, pid)
	if err != nil {
		s.writeStoreError(w, "delete project", err, errMsgs{
			store.ErrNotFound:  "project not found",
			store.ErrForbidden: "only a workspace admin can delete projects",
		})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}

// projectOwnerFromJSON reads PATCH ownerId. An omitted key keeps the
// current owner. null and "" clear it. Any other value must be a user id.
func projectOwnerFromJSON(w http.ResponseWriter, raw json.RawMessage) (id *uuid.UUID, clear bool, ok bool) {
	raw = json.RawMessage(strings.TrimSpace(string(raw)))
	if len(raw) == 0 {
		return nil, false, true
	}
	if string(raw) == "null" {
		return nil, true, true
	}
	var s string
	if err := json.Unmarshal(raw, &s); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid ownerId", "", nil)
		return nil, false, false
	}
	if s == "" {
		return nil, true, true
	}
	parsed, err := uuid.Parse(s)
	if err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid ownerId", "", nil)
		return nil, false, false
	}
	return &parsed, false, true
}

func parseOptionalUUID(w http.ResponseWriter, raw *string) (*uuid.UUID, bool) {
	if raw == nil || *raw == "" {
		return nil, true
	}
	id, err := uuid.Parse(*raw)
	if err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid ownerId", "", nil)
		return nil, false
	}
	return &id, true
}
