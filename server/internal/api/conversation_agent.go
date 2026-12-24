package api

import (
	"encoding/json"
	"net/http"
	"path"
	"strings"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/pimsg"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// The browser coach's routes (docs/plans/2026-12-24-coach-browser-agent.md).
// They are open to an agent token, which is what its worker holds.
func (s *Server) registerConversationAgentRoutes(mux *http.ServeMux) {
	// Pi's streamProxy adds "/api/stream" to the base address it is given.
	mux.HandleFunc("POST /api/v1/conversations/{id}/api/stream", s.requireAuth(s.handleBrowserStream))
	mux.HandleFunc("GET /api/v1/conversations/{id}/state", s.requireAuth(s.handleGetAgentState))
	mux.HandleFunc("POST /api/v1/conversations/{id}/state", s.requireAuth(s.handleSaveAgentState))
}

// ownConversation loads the caller's conversation; on nil it has answered.
func (s *Server) ownConversation(w http.ResponseWriter, r *http.Request) *store.AgentConversation {
	userID, _ := UserID(r.Context())
	cid, ok := pathUUID(w, r, "id")
	if !ok {
		return nil
	}
	conv, err := s.store.GetConversationForOwner(r.Context(), cid, userID)
	if err != nil {
		s.writeStoreError(w, "get conversation", err, errMsgs{store.ErrNotFound: "conversation not found"})
		return nil
	}
	return conv
}

func (s *Server) handleBrowserStream(w http.ResponseWriter, r *http.Request) {
	conv := s.ownConversation(w, r)
	if conv == nil {
		return
	}
	if conv.Status != "active" {
		httpx.WriteError(w, http.StatusConflict, "this conversation has ended", "", nil)
		return
	}
	if s.coach == nil {
		httpx.WriteError(w, http.StatusServiceUnavailable, "coach is not configured", "", nil)
		return
	}
	s.coach.HandleBrowserStream(w, r, conv.ID, conv.UserID, conv.WorkspaceID)
}

type agentStateView struct {
	Messages []json.RawMessage `json:"messages"`
	Files    map[string]string `json:"files"`
}

func (s *Server) handleGetAgentState(w http.ResponseWriter, r *http.Request) {
	conv := s.ownConversation(w, r)
	if conv == nil {
		return
	}
	st, err := s.store.GetAgentState(r.Context(), conv.UserID, conv.ID)
	if err != nil {
		s.writeStoreError(w, "get agent state", err, nil)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, agentStateView{Messages: st.Messages, Files: st.Files})
}

type saveAgentStateRequest struct {
	// After is how many messages the browser knows to be saved already.
	After    int                `json:"after"`
	Messages []json.RawMessage  `json:"messages"`
	Files    map[string]*string `json:"files"` // null deletes the file
}

func (s *Server) handleSaveAgentState(w http.ResponseWriter, r *http.Request) {
	conv := s.ownConversation(w, r)
	if conv == nil {
		return
	}
	var req saveAgentStateRequest
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	steps, err := agentSteps(req.Messages)
	if err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid messages", "", nil)
		return
	}
	for name := range req.Files {
		if !validAgentPath(name) {
			httpx.WriteError(w, http.StatusBadRequest, "invalid file path", "", nil)
			return
		}
	}
	if err := s.store.SaveAgentState(r.Context(), conv.UserID, conv.ID, req.After, steps, req.Files); err != nil {
		s.writeStoreError(w, "save agent state", err, errMsgs{
			store.ErrConflict:   "this conversation moved on in another tab; reload it",
			store.ErrValidation: "too much to save in this conversation",
		})
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

// agentSteps prepares the browser's messages for storage: the transcript's role
// and text beside the message itself, without tool output.
func agentSteps(raw []json.RawMessage) ([]store.AgentStep, error) {
	steps := make([]store.AgentStep, len(raw))
	for i, r := range raw {
		m, err := pimsg.Parse(r)
		if err != nil {
			return nil, err
		}
		if m.Role == pimsg.RoleSystem {
			return nil, pimsg.ErrInvalid // instructions never come from saved history
		}
		steps[i] = store.AgentStep{Role: m.Role, Content: m.Text}
		if m.Role == pimsg.RoleToolResult {
			steps[i].Role, steps[i].Content = "tool", ""
		}
		if steps[i].Payload, err = pimsg.ForStorage(r, m); err != nil {
			return nil, err
		}
	}
	return steps, nil
}

// validAgentPath accepts a plain path relative to the agent's workspace.
func validAgentPath(p string) bool {
	return p != "." && p == path.Clean(p) && !strings.HasPrefix(p, "/") && p != ".." && !strings.HasPrefix(p, "../")
}
