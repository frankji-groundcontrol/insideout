package api

import (
	"net/http"
	"time"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

func (s *Server) registerBookmarkRoutes(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/v1/bookmarks", s.requireAuth(s.handleListBookmarks))
	mux.HandleFunc("PUT /api/v1/roadmap/{nid}/bookmark", s.requireAuth(s.handleAddBookmark))
	mux.HandleFunc("DELETE /api/v1/roadmap/{nid}/bookmark", s.requireAuth(s.handleRemoveBookmark))
}

type bookmarkView struct {
	roadmapNodeReadView
	WorkspaceID string    `json:"workspaceId"`
	CreatedAt   time.Time `json:"createdAt"`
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
	if err := s.store.AddBookmark(r.Context(), userID, nid); err != nil {
		s.writeStoreError(w, "add bookmark", err, errMsgs{store.ErrNotFound: "node not found"})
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
