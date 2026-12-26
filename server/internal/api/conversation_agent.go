package api

import (
	"encoding/json"
	"net/http"
	"path"
	"strings"
	"unicode/utf8"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/pimsg"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// maxSummary is the CHECK on agent_conversations.summary, in characters.
const maxSummary = 40_000

// The browser coach's routes (docs/plans/2026-12-24-coach-browser-agent.md).
// They are open to an agent token, which is what its worker holds.
func (s *Server) registerConversationAgentRoutes(mux *http.ServeMux) {
	// Pi's streamProxy adds "/api/stream" to the base address it is given.
	mux.HandleFunc("POST /api/v1/conversations/{id}/api/stream", s.requireAuth(s.handleBrowserStream))
	mux.HandleFunc("GET /api/v1/conversations/{id}/state", s.requireAuth(s.handleGetAgentState))
	mux.HandleFunc("POST /api/v1/conversations/{id}/state", s.requireAuth(s.handleSaveAgentState))
	mux.HandleFunc("POST /api/v1/conversations/{id}/summary/api/stream", s.requireAuth(s.handleSummaryStream))
	mux.HandleFunc("POST /api/v1/conversations/{id}/check/api/stream", s.requireAuth(s.handleCheckStream))
	mux.HandleFunc("POST /api/v1/conversations/{id}/summary", s.requireAuth(s.handleSaveSummary))
	mux.HandleFunc("POST /api/v1/conversations/{id}/web", s.requireAuth(s.handleWeb))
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

// coachable loads the caller's conversation when the coach can work on it; on
// nil it has answered. A finished phone chat goes on here: this coach has no
// final stage.
func (s *Server) coachable(w http.ResponseWriter, r *http.Request) *store.AgentConversation {
	conv := s.ownConversation(w, r)
	if conv == nil || !s.coachAvailable(w) {
		return nil
	}
	return conv
}

func (s *Server) coachAvailable(w http.ResponseWriter) bool {
	if s.coach == nil {
		httpx.WriteError(w, http.StatusServiceUnavailable, "coach is not configured", "", nil)
		return false
	}
	return true
}

func (s *Server) handleBrowserStream(w http.ResponseWriter, r *http.Request) {
	if conv := s.coachable(w, r); conv != nil {
		s.coach.HandleBrowserStream(w, r, conv.ID, conv.UserID, conv.WorkspaceID)
	}
}

func (s *Server) handleSummaryStream(w http.ResponseWriter, r *http.Request) {
	if conv := s.coachable(w, r); conv != nil {
		s.coach.HandleSummaryStream(w, r, conv.ID, conv.UserID)
	}
}

func (s *Server) handleCheckStream(w http.ResponseWriter, r *http.Request) {
	if conv := s.coachable(w, r); conv != nil {
		s.coach.HandleCheckStream(w, r, conv.ID, conv.UserID)
	}
}

func (s *Server) handleWeb(w http.ResponseWriter, r *http.Request) {
	if conv := s.coachable(w, r); conv != nil {
		s.coach.HandleWeb(w, r, conv)
	}
}

type saveSummaryRequest struct {
	// From is how many messages the notes it replaces covered.
	From    int    `json:"from"`
	Steps   int    `json:"summarySteps"`
	Summary string `json:"summary"`
}

func (s *Server) handleSaveSummary(w http.ResponseWriter, r *http.Request) {
	conv := s.ownConversation(w, r)
	if conv == nil {
		return
	}
	var req saveSummaryRequest
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	size := utf8.RuneCountInString(req.Summary)
	if req.From < 0 || req.Steps <= req.From || size == 0 || size > maxSummary || strings.Contains(req.Summary, "\x00") {
		httpx.WriteError(w, http.StatusBadRequest, "invalid summary", "", nil)
		return
	}
	if err := s.store.SaveAgentSummary(r.Context(), conv.UserID, conv.ID, req.From, req.Steps, req.Summary); err != nil {
		s.writeStoreError(w, "save summary", err, errMsgs{store.ErrConflict: "this conversation was summarised in another tab"})
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

type agentStateView struct {
	Messages []json.RawMessage `json:"messages"`
	Files    map[string]string `json:"files"`
	// Summary stands in for the first SummarySteps messages in a model call.
	Summary      string `json:"summary"`
	SummarySteps int    `json:"summarySteps"`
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
	httpx.WriteJSON(w, http.StatusOK, agentStateView{Messages: st.Messages, Files: st.Files, Summary: st.Summary, SummarySteps: st.SummarySteps})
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
// and text beside the message itself, without tool output. The text of a reply
// that was cut off says so, like the phone coach's.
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
		steps[i] = store.AgentStep{Role: m.Role, Content: m.Text, Images: m.Images}
		if m.Role == pimsg.RoleToolResult {
			steps[i].Role, steps[i].Content = "tool", ""
		} else if m.Unfinished && m.Text != "" {
			steps[i].Content += "\n\n[interrupted]"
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
