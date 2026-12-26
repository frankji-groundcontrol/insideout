package api

import (
	"errors"
	"io"
	"net/http"
	"strings"
	"unicode/utf8"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

const (
	maxChatTitle  = 120 // the CHECK on agent_conversations.title, in characters
	autoChatTitle = 80
	maxChatSearch = 200
	maxChatWords  = 8
)

// The person's chats on a PRD: list, start, rename, delete, and undo of what
// the coach wrote.
func (s *Server) registerConversationHistoryRoutes(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/v1/prds/{id}/conversations", s.requireAuth(s.handleListPrdConversations))
	mux.HandleFunc("POST /api/v1/prds/{id}/conversations", s.requireAuth(s.handleNewPrdConversation))
	mux.HandleFunc("GET /api/v1/projects/{pid}/conversations", s.requireAuth(s.handleListProjectConversations))
	mux.HandleFunc("POST /api/v1/projects/{pid}/conversations", s.requireAuth(s.handleNewProjectConversation))
	mux.HandleFunc("PATCH /api/v1/conversations/{id}", s.requireAuth(s.handleRenameConversation))
	mux.HandleFunc("DELETE /api/v1/conversations/{id}", s.requireAuth(s.handleDeleteConversation))
	mux.HandleFunc("POST /api/v1/conversations/{id}/writes/{writeId}/undo", s.requireAuth(s.handleUndoPrdWrite))
}

// chatTitle is the person's own name for a chat, else the start of its first
// message on one line.
func chatTitle(c store.AgentConversation) string {
	if c.Title != "" {
		return c.Title
	}
	title := []rune(strings.Join(strings.Fields(c.FirstMessage), " "))
	return string(title[:min(len(title), autoChatTitle)])
}

// handleListPrdConversations lists the person's chats, or with ?q= those that
// hold all its words.
func (s *Server) handleListPrdConversations(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	words, ok := chatSearch(w, r)
	if !ok {
		return
	}
	if _, err := s.store.GetPrdForMember(r.Context(), pid, userID); err != nil {
		s.writeStoreError(w, "get prd", err, errMsgs{store.ErrNotFound: "PRD not found"})
		return
	}
	convs, err := s.store.ListConversationsForPrd(r.Context(), userID, pid, words)
	if err != nil {
		s.writeStoreError(w, "list prd conversations", err, nil)
		return
	}
	s.writeConversations(w, convs)
}

// chatSearch reads the words of ?q=; on false it has answered.
func chatSearch(w http.ResponseWriter, r *http.Request) ([]string, bool) {
	q := r.URL.Query().Get("q")
	if tooLong(q, maxChatSearch) || strings.Contains(q, "\x00") || !utf8.ValidString(q) {
		httpx.WriteError(w, http.StatusBadRequest, "invalid search (max 200 characters)", "", nil)
		return nil, false
	}
	words := strings.Fields(q)
	return words[:min(len(words), maxChatWords)], true
}

func (s *Server) writeConversations(w http.ResponseWriter, convs []store.AgentConversation) {
	views := make([]conversationView, len(convs))
	for i, c := range convs {
		views[i] = s.conversationResponse(c)
	}
	httpx.WriteJSON(w, http.StatusOK, views)
}

// handleListProjectConversations lists the person's chats about a project's
// plan, last used first, or with ?q= those that hold all its words.
func (s *Server) handleListProjectConversations(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	words, ok := chatSearch(w, r)
	if !ok {
		return
	}
	convs, err := s.store.ListConversationsForProject(r.Context(), userID, pid, words)
	if err != nil {
		s.writeStoreError(w, "list project conversations", err, errMsgs{store.ErrNotFound: "project not found"})
		return
	}
	s.writeConversations(w, convs)
}

func (s *Server) handleNewProjectConversation(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "pid")
	if !ok {
		return
	}
	var req startConversationRequest
	if err := httpx.DecodeJSON(r, &req); err != nil && !errors.Is(err, io.EOF) {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	conv, err := s.store.NewConversationForProject(r.Context(), userID, pid, req.Locale)
	if err != nil {
		s.writeStoreError(w, "new project conversation", err, errMsgs{store.ErrNotFound: "project not found"})
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, s.conversationResponse(*conv))
}

func (s *Server) handleNewPrdConversation(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	var req startConversationRequest
	if err := httpx.DecodeJSON(r, &req); err != nil && !errors.Is(err, io.EOF) {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	conv, err := s.store.NewConversationForPrd(r.Context(), userID, pid, req.Locale)
	if err != nil {
		s.writeStoreError(w, "new prd conversation", err, errMsgs{
			store.ErrNotFound:  "PRD not found",
			store.ErrForbidden: "only the author or a workspace admin can coach this PRD",
		})
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, s.conversationResponse(*conv))
}

type renameConversationRequest struct {
	Title string `json:"title"`
}

func (s *Server) handleRenameConversation(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	cid, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	var req renameConversationRequest
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	title := strings.TrimSpace(req.Title)
	if tooLong(title, maxChatTitle) || strings.Contains(title, "\x00") {
		httpx.WriteError(w, http.StatusBadRequest, "invalid title (max 120 characters)", "", nil)
		return
	}
	conv, err := s.store.RenameConversation(r.Context(), userID, cid, title)
	if err != nil {
		s.writeStoreError(w, "rename conversation", err, errMsgs{store.ErrNotFound: "conversation not found"})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, s.conversationResponse(*conv))
}

func (s *Server) handleDeleteConversation(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	cid, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	if err := s.store.DeleteConversation(r.Context(), userID, cid); err != nil {
		s.writeStoreError(w, "delete conversation", err, errMsgs{store.ErrNotFound: "conversation not found"})
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *Server) handleUndoPrdWrite(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	cid, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	wid, ok := pathUUID(w, r, "writeId")
	if !ok {
		return
	}
	prd, err := s.store.UndoPrdWrite(r.Context(), userID, cid, wid)
	if err != nil {
		s.writePrdWriteError(w, "undo prd write", err, errMsgs{
			store.ErrNotFound:  "no such change in this conversation",
			store.ErrForbidden: "only the author or a workspace admin can edit this PRD",
		})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, prdResponse(*prd))
}
