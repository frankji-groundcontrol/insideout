package api

import (
	"net/http"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
	"github.com/google/uuid"
)

// Deleting a PRD, and moving it to another project.

const prdKeeperRequired = "only the PRD's author or a workspace admin can do this"

var prdLifeErrors = errMsgs{store.ErrNotFound: "PRD not found", store.ErrForbidden: prdKeeperRequired}

// handlePrdContents counts what a delete would take, for the question before it.
func (s *Server) handlePrdContents(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	c, err := s.store.ReadPrdContents(r.Context(), userID, pid)
	if err != nil {
		s.writeStoreError(w, "count prd contents", err, prdLifeErrors)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]int{"chats": c.Chats, "revisions": c.Revisions, "commits": c.Commits, "tasks": c.Tasks})
}

func (s *Server) handleDeletePrd(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	if err := s.store.DeletePrd(r.Context(), userID, pid); err != nil {
		s.writeStoreError(w, "delete prd", err, prdLifeErrors)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

type movePrdRequest struct {
	// ProjectID is where it goes; null or "" takes it out of its project.
	ProjectID *string `json:"projectId"`
}

func (s *Server) handleMovePrd(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	var req movePrdRequest
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	var to *uuid.UUID
	if req.ProjectID != nil && *req.ProjectID != "" {
		id, err := uuid.Parse(*req.ProjectID)
		if err != nil {
			httpx.WriteError(w, http.StatusBadRequest, "projectId must be a UUID", "", nil)
			return
		}
		to = &id
	}
	prd, err := s.store.MovePrd(r.Context(), userID, pid, to)
	if err != nil {
		s.writeStoreError(w, "move prd", err, errMsgs{
			store.ErrNotFound:  "no such PRD or project",
			store.ErrForbidden: "moving a PRD takes its author or a workspace admin, with edit access to the project it goes to",
		})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, prdResponse(*prd))
}
