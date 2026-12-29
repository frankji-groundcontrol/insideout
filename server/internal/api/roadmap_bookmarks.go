package api

import (
	"errors"
	"io"
	"net/http"
	"time"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

func (s *Server) registerBookmarkRoutes(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/v1/bookmarks", s.requireAuth(s.handleListBookmarks))
	mux.HandleFunc("PUT /api/v1/roadmap/{nid}/bookmark", s.requireAuth(s.handleAddBookmark))
	mux.HandleFunc("PATCH /api/v1/roadmap/{nid}/bookmark", s.requireAuth(s.handleUpdateBookmark))
	mux.HandleFunc("DELETE /api/v1/roadmap/{nid}/bookmark", s.requireAuth(s.handleRemoveBookmark))
}

type bookmarkView struct {
	roadmapNodeReadView
	WorkspaceID string         `json:"workspaceId"`
	NotifyMode  string         `json:"notifyMode"`
	Late        int            `json:"late"`
	WaitsOn     []nodeLinkView `json:"waitsOn"`
	Blocking    []nodeLinkView `json:"blocking"`
	UnreadCount int            `json:"unreadCount"`
	CreatedAt   time.Time      `json:"createdAt"`
}

func (s *Server) handleListBookmarks(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	items, err := s.store.ListBookmarks(r.Context(), userID)
	if err != nil {
		s.writeStoreError(w, "list bookmarks", err, nil)
		return
	}
	now := s.now()
	out := make([]bookmarkView, 0, len(items))
	for _, it := range items {
		anc := make([]nodeRefView, len(it.Ancestors))
		for i, a := range it.Ancestors {
			anc[i] = nodeRefResponse(a)
		}
		out = append(out, bookmarkView{
			roadmapNodeReadView: roadmapNodeReadView{
				Node:        roadmapNodeResponse(it.Node, now),
				Ancestors:   anc,
				ProjectID:   it.Node.ProjectID.String(),
				ProjectName: it.ProjectName,
			},
			WorkspaceID: it.WorkspaceID.String(),
			NotifyMode:  it.NotifyMode,
			Late:        it.Late,
			WaitsOn:     linkViews(it.WaitsOn),
			Blocking:    linkViews(it.Blocking),
			UnreadCount: it.UnreadCount,
			CreatedAt:   it.CreatedAt,
		})
	}
	httpx.WriteJSON(w, http.StatusOK, out)
}

func (s *Server) handleAddBookmark(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	nid, ok := pathUUID(w, r, "nid")
	if !ok {
		return
	}
	var req struct {
		NotifyMode *string `json:"notifyMode"`
	}
	if r.Body != nil && r.ContentLength != 0 {
		err := httpx.DecodeJSON(r, &req)
		if err != nil && !errors.Is(err, io.EOF) {
			httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
			return
		}
		// Reject explicit null or empty string only when a JSON body decoded.
		if err == nil && (req.NotifyMode == nil || !store.ValidNotifyMode(*req.NotifyMode)) {
			httpx.WriteError(w, http.StatusBadRequest, store.ErrInvalidNotifyMode.Error(), "invalid_notify_mode", nil)
			return
		}
	}
	var mode []string
	if req.NotifyMode != nil {
		mode = []string{*req.NotifyMode}
	}
	if err := s.store.AddBookmark(r.Context(), userID, nid, mode...); err != nil {
		if errors.Is(err, store.ErrInvalidNotifyMode) {
			httpx.WriteError(w, http.StatusBadRequest, err.Error(), "invalid_notify_mode", nil)
			return
		}
		s.writeStoreError(w, "add bookmark", err, errMsgs{store.ErrNotFound: "node not found"})
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) handleUpdateBookmark(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	nid, ok := pathUUID(w, r, "nid")
	if !ok {
		return
	}
	var req struct {
		NotifyMode string     `json:"notifyMode"`
		NoticeID   *uuid.UUID `json:"noticeId,omitempty"`
		EventRev   *int       `json:"eventRev,omitempty"`
	}
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	var guard []store.BookmarkMuteGuard
	if req.NoticeID != nil || req.EventRev != nil {
		if req.NoticeID == nil || *req.NoticeID == uuid.Nil || req.EventRev == nil || *req.EventRev <= 0 || *req.EventRev > 1<<31-1 {
			httpx.WriteError(w, http.StatusBadRequest, "noticeId and positive eventRev must be provided together", "", nil)
			return
		}
		guard = []store.BookmarkMuteGuard{{NoticeID: *req.NoticeID, EventRev: *req.EventRev}}
	}
	if err := s.store.SetBookmarkNotifyMode(r.Context(), userID, nid, req.NotifyMode, guard...); err != nil {
		if errors.Is(err, store.ErrInvalidNotifyMode) {
			httpx.WriteError(w, http.StatusBadRequest, err.Error(), "invalid_notify_mode", nil)
			return
		}
		s.writeStoreError(w, "update bookmark", err, errMsgs{store.ErrNotFound: "bookmark not found"})
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) handleRemoveBookmark(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	nid, ok := pathUUID(w, r, "nid")
	if !ok {
		return
	}
	if err := s.store.RemoveBookmark(r.Context(), userID, nid); err != nil {
		s.writeStoreError(w, "remove bookmark", err, nil)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
