package api

import (
	"net/http"
	"strings"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// Who can open a project, a PRD or a task (docs/architecture/page-access.md).
// The three kinds answer alike; each route takes Manage on the page, and none
// is open to an agent token.

func (s *Server) registerPageAccessRoutes(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/v1/projects/{pid}/access", s.requireAuth(s.handleReadPageAccess))
	mux.HandleFunc("PATCH /api/v1/projects/{pid}/access", s.requireAuth(s.handleRestrictPage))
	mux.HandleFunc("PUT /api/v1/projects/{pid}/access/{userId}", s.requireAuth(s.handleSharePage))
	mux.HandleFunc("DELETE /api/v1/projects/{pid}/access/{userId}", s.requireAuth(s.handleUnsharePage))
	mux.HandleFunc("GET /api/v1/prds/{pid}/access", s.requireAuth(s.handleReadPageAccess))
	mux.HandleFunc("PATCH /api/v1/prds/{pid}/access", s.requireAuth(s.handleRestrictPage))
	mux.HandleFunc("PUT /api/v1/prds/{pid}/access/{userId}", s.requireAuth(s.handleSharePage))
	mux.HandleFunc("DELETE /api/v1/prds/{pid}/access/{userId}", s.requireAuth(s.handleUnsharePage))
	mux.HandleFunc("GET /api/v1/roadmap/{pid}/access", s.requireAuth(s.handleReadPageAccess))
	mux.HandleFunc("PATCH /api/v1/roadmap/{pid}/access", s.requireAuth(s.handleRestrictPage))
	mux.HandleFunc("PUT /api/v1/roadmap/{pid}/access/{userId}", s.requireAuth(s.handleSharePage))
	mux.HandleFunc("DELETE /api/v1/roadmap/{pid}/access/{userId}", s.requireAuth(s.handleUnsharePage))
}

// pageKind reads the kind of page from the route.
func pageKind(r *http.Request) store.PageKind {
	switch {
	case strings.Contains(r.Pattern, "/projects/"):
		return store.PageProject
	case strings.Contains(r.Pattern, "/prds/"):
		return store.PagePrd
	}
	return store.PageTask
}

type pageAccessView struct {
	// Restricted: only the people below open the page; it does not follow its
	// parent. Open: everyone in the workspace can view it.
	Restricted bool             `json:"restricted"`
	Open       bool             `json:"open"`
	People     []pagePersonView `json:"people"`
}

type pagePersonView struct {
	UserID string `json:"userId"`
	Name   string `json:"name"`
	Level  string `json:"level"` // view, edit or manage
	// Reason: workspace_owner, workspace_manager, project_owner, author,
	// in_charge or grant, with the page it lies on.
	Reason string           `json:"reason"`
	Source *pageRefView     `json:"source"`
	Grant  *pageGrantFields `json:"grant"` // given on this page: the part that can be changed here
}

type pageRefView struct {
	Kind  string `json:"kind"` // project, prd or task; workspace in an alert
	ID    string `json:"id"`
	Title string `json:"title"`
}

// pageGrantFields is a level on a page. Below: on the pages that follow it too.
type pageGrantFields struct {
	Level string `json:"level"`
	Below bool   `json:"below"`
}

var pageAccessMsgs = errMsgs{
	store.ErrNotFound:      "page or person not found",
	store.ErrForbidden:     "only someone who manages this page can see or change who opens it",
	store.ErrNoticeChanged: "this request was already answered",
}

func (s *Server) handleReadPageAccess(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	id, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	a, err := s.store.ReadPageAccess(r.Context(), userID, pageKind(r), id)
	if err != nil {
		s.writeStoreError(w, "read page access", err, pageAccessMsgs)
		return
	}
	out := pageAccessView{Restricted: a.Restricted, Open: a.Open, People: make([]pagePersonView, len(a.People))}
	for i, p := range a.People {
		v := pagePersonView{UserID: p.UserID.String(), Name: p.Name, Level: p.Level.String(), Reason: p.Reason}
		if p.SourceID != nil {
			v.Source = &pageRefView{Kind: *p.SourceKind, ID: p.SourceID.String(), Title: *p.SourceTitle}
		}
		if p.Own != nil {
			v.Grant = &pageGrantFields{Level: p.Own.Level.String(), Below: p.Own.Below}
		}
		out.People[i] = v
	}
	httpx.WriteJSON(w, http.StatusOK, out)
}

func (s *Server) handleRestrictPage(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	id, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	var req struct {
		Restricted *bool `json:"restricted"`
	}
	if err := httpx.DecodeJSON(r, &req); err != nil || req.Restricted == nil {
		httpx.WriteError(w, http.StatusBadRequest, "restricted must be true or false", "", nil)
		return
	}
	s.answerAccessChange(w, s.store.SetPageRestricted(r.Context(), userID, pageKind(r), id, *req.Restricted))
}

var grantLevels = map[string]store.Access{"view": store.AccessView, "edit": store.AccessEdit, "manage": store.AccessManage}

func (s *Server) handleSharePage(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	id, person, ok := pageAndPerson(w, r)
	if !ok {
		return
	}
	var req struct {
		Level    string     `json:"level"`
		Below    bool       `json:"below"`
		NoticeID *uuid.UUID `json:"noticeId,omitempty"`
	}
	req.Below = true
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	level, ok := grantLevels[req.Level]
	if !ok {
		httpx.WriteError(w, http.StatusBadRequest, "level must be view, edit or manage", "", nil)
		return
	}
	var noticeArg []uuid.UUID
	if req.NoticeID != nil {
		noticeArg = []uuid.UUID{*req.NoticeID}
	}
	s.answerAccessChange(w, s.store.SharePage(r.Context(), userID, pageKind(r), id, person, store.PageGrant{Level: level, Below: req.Below}, noticeArg...))
}

func (s *Server) handleUnsharePage(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	if id, person, ok := pageAndPerson(w, r); ok {
		s.answerAccessChange(w, s.store.UnsharePage(r.Context(), userID, pageKind(r), id, person))
	}
}

func pageAndPerson(w http.ResponseWriter, r *http.Request) (id, person uuid.UUID, ok bool) {
	if id, ok = pathUUID(w, r, "pid"); ok {
		person, ok = pathUUID(w, r, "userId")
	}
	return id, person, ok
}

func (s *Server) answerAccessChange(w http.ResponseWriter, err error) {
	if err != nil {
		s.writeStoreError(w, "change page access", err, pageAccessMsgs)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]bool{"ok": true})
}
