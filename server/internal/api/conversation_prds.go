package api

import (
	"net/http"
	"strings"

	"github.com/frankji-groundcontrol/insideout/server/internal/agent"
	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

const (
	maxFoundPrds   = 20
	maxSearchTerms = 10
)

// What the browser coach does with PRDs. The routes hang off the conversation,
// so the server, not the browser, decides which PRD is open and records which
// others were read.
func (s *Server) registerConversationPrdRoutes(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/v1/conversations/{id}/prds", s.requireAuth(s.handleFindPrds))
	mux.HandleFunc("POST /api/v1/conversations/{id}/prds/{prdId}/read", s.requireAuth(s.handleReadOtherPrd))
	mux.HandleFunc("POST /api/v1/conversations/{id}/draft", s.requireAuth(s.handleDraftSection))
}

// foundPrdView has no text: a search shows which PRDs exist, reading is separate.
type foundPrdView struct {
	ID        string `json:"id"`
	Title     string `json:"title"`
	Status    string `json:"status"`
	Author    string `json:"author"`
	UpdatedAt string `json:"updatedAt"`
}

// handleFindPrds lists the workspace's other PRDs holding any ?q=, best match
// first, or the newest when there is none.
func (s *Server) handleFindPrds(w http.ResponseWriter, r *http.Request) {
	conv := s.ownConversation(w, r)
	if conv == nil {
		return
	}
	var terms []string
	for _, q := range r.URL.Query()["q"] {
		if q = strings.TrimSpace(q); q != "" && len(terms) < maxSearchTerms {
			terms = append(terms, q)
		}
	}
	found, err := s.store.SearchWorkspacePrds(r.Context(), conv.UserID, conv.WorkspaceID, conv.PrdID, terms, maxFoundPrds)
	if err != nil {
		s.writeStoreError(w, "find prds", err, nil)
		return
	}
	views := make([]foundPrdView, len(found))
	for i, p := range found {
		views[i] = foundPrdView{ID: p.ID.String(), Title: p.Title, Status: p.Status, Author: p.AuthorName, UpdatedAt: p.UpdatedAt.Format(timeLayout)}
	}
	httpx.WriteJSON(w, http.StatusOK, views)
}

// handleReadOtherPrd hands the coach another PRD of the same workspace. The
// source is recorded first: a read the person cannot see does not happen.
func (s *Server) handleReadOtherPrd(w http.ResponseWriter, r *http.Request) {
	conv := s.ownConversation(w, r)
	if conv == nil {
		return
	}
	pid, ok := pathUUID(w, r, "prdId")
	if !ok {
		return
	}
	prd, err := s.store.GetPrdForMember(r.Context(), pid, conv.UserID)
	if err == nil && (prd.WorkspaceID != conv.WorkspaceID || prd.ID == conv.PrdID) {
		err = store.ErrNotFound
	}
	if err != nil {
		s.writeStoreError(w, "read other prd", err, errMsgs{store.ErrNotFound: "no such other PRD in this workspace"})
		return
	}
	src := store.MessageSource{ID: prd.ID, Title: prd.Title}
	if err := s.store.AddReplySource(r.Context(), conv.UserID, conv.ID, src); err != nil {
		s.writeStoreError(w, "record source", err, errMsgs{store.ErrNotFound: "save the coach's reply before reading for it"})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, prdResponse(*prd))
}

type draftSectionRequest struct {
	Section  string `json:"section"`
	Markdown string `json:"markdown"`
	// Was is the text the coach last read there. If the section says something
	// else by now, a person changed it, and their edit stays.
	Was string `json:"was"`
	// Proof is what the plain lines rest on.
	Proof []store.Proof `json:"proof"`
	// EndApproval: the person agreed that this sets an approved PRD back to draft.
	EndApproval bool `json:"endApproval"`
}

// handleDraftSection writes one section of the conversation's own PRD.
func (s *Server) handleDraftSection(w http.ResponseWriter, r *http.Request) {
	conv := s.ownPrdConversation(w, r)
	if conv == nil {
		return
	}
	var req draftSectionRequest
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	if !validSectionKey[req.Section] {
		httpx.WriteError(w, http.StatusBadRequest, unknownSectionKey(req.Section), "", nil)
		return
	}
	proof := req.Proof
	if len(proof) > 0 {
		words, err := s.store.PrdWords(r.Context(), conv.UserID, conv.PrdID)
		if err != nil {
			s.writeStoreError(w, "read the person's words", err, nil)
			return
		}
		proof = agent.CheckProof(proof, req.Markdown, words)
	}
	prd, err := s.store.DraftSection(r.Context(), conv.UserID, conv.ID, conv.PrdID, req.Section, req.Markdown, req.Was, proof, req.EndApproval)
	if err != nil {
		s.writePrdWriteError(w, "draft prd section", err, errMsgs{
			store.ErrNotFound:  "save the coach's reply before drafting for it",
			store.ErrForbidden: prdEditRequired,
			store.ErrConflict:  "the PRD changed since you read it",
		})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, prdResponse(*prd))
}
