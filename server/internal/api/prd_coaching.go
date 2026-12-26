package api

import (
	"net/http"
	"regexp"
	"slices"
	"strings"
	"unicode/utf8"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/agent"
	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// maxFactText is the CHECK on prd_facts, in characters.
const maxFactText = 1000

var factTopic = regexp.MustCompile(`^[a-zA-Z]{1,40}$`)

// What the PRD harness keeps about a PRD (docs/plans/2026-12-25-prd-harness.md):
// the person's facts and the last review.
func (s *Server) registerPrdCoachingRoutes(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/v1/prds/{id}/coaching", s.requireAuth(s.handleGetCoaching))
	mux.HandleFunc("POST /api/v1/conversations/{id}/facts", s.requireAuth(s.handleAddFact))
	mux.HandleFunc("POST /api/v1/conversations/{id}/review/api/stream", s.requireAuth(s.handleReviewStream))
	mux.HandleFunc("POST /api/v1/conversations/{id}/review", s.requireAuth(s.handleSaveReview))
	mux.HandleFunc("POST /api/v1/prds/{id}/findings/{fid}", s.requireAuth(s.handleAnswerFinding))
}

type coachingView struct {
	Facts []store.PrdFact `json:"facts"`
	// Reviewed is false until the first review; Findings are the open ones.
	Reviewed bool                  `json:"reviewed"`
	Findings []store.ReviewFinding `json:"findings"`
}

// handleGetCoaching answers with the caller's own facts and open findings:
// nobody else sees what a person told their coach.
func (s *Server) handleGetCoaching(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	prdID, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	s.writeCoaching(w, r, userID, prdID)
}

func (s *Server) writeCoaching(w http.ResponseWriter, r *http.Request, userID, prdID uuid.UUID) {
	prd, err := s.store.GetPrdForMember(r.Context(), prdID, userID)
	if err != nil {
		s.writeStoreError(w, "get prd", err, nil)
		return
	}
	facts, err := s.store.ListPrdFacts(r.Context(), userID, prdID)
	if err != nil {
		s.writeStoreError(w, "list prd facts", err, nil)
		return
	}
	review, err := s.store.LatestPrdReview(r.Context(), userID, prdID)
	if err != nil {
		s.writeStoreError(w, "latest review", err, nil)
		return
	}
	view := coachingView{Facts: facts, Reviewed: review != nil, Findings: []store.ReviewFinding{}}
	if review != nil {
		// A finding is over once the person answered it or its words are gone.
		for _, f := range review.Findings {
			if f.Status == agent.FindingOpen && (f.Quote == "" || agent.QuoteStands(f, prd.Sections)) {
				view.Findings = append(view.Findings, f)
			}
		}
	}
	httpx.WriteJSON(w, http.StatusOK, view)
}

type addFactRequest struct {
	Kind     string     `json:"kind"`
	Topic    string     `json:"topic"`
	Text     string     `json:"text"`
	Quote    string     `json:"quote"`
	Replaces *uuid.UUID `json:"replaces"`
}

// Project chats can read other PRDs, but only a PRD chat has a draft, facts
// and a review of its own. Check ownership before disclosing the chat kind.
func (s *Server) ownPrdConversation(w http.ResponseWriter, r *http.Request) *store.AgentConversation {
	conv := s.ownConversation(w, r)
	if conv != nil && conv.PrdID == uuid.Nil {
		httpx.WriteError(w, http.StatusNotFound, "a PRD conversation is required", "", nil)
		return nil
	}
	return conv
}

func (q addFactRequest) valid() bool {
	fits := func(s string) bool { return utf8.RuneCountInString(s) <= maxFactText && !strings.Contains(s, "\x00") }
	kinds := []string{store.FactSaid, store.FactUnknown, store.FactGo, store.FactField}
	return slices.Contains(kinds, q.Kind) && factTopic.MatchString(q.Topic) && fits(q.Text) && fits(q.Quote) &&
		(q.Kind != store.FactSaid || strings.TrimSpace(q.Text) != "")
}

// handleAddFact records what the person said, after checking that they did.
func (s *Server) handleAddFact(w http.ResponseWriter, r *http.Request) {
	conv := s.ownPrdConversation(w, r)
	if conv == nil {
		return
	}
	var req addFactRequest
	if err := httpx.DecodeJSON(r, &req); err != nil || !req.valid() {
		httpx.WriteError(w, http.StatusBadRequest, "invalid fact", "", nil)
		return
	}
	words, err := s.store.PrdWords(r.Context(), conv.UserID, conv.PrdID)
	if err != nil {
		s.writeStoreError(w, "prd words", err, nil)
		return
	}
	fact := store.PrdFact{Kind: req.Kind, Topic: req.Topic, Text: req.Text, Quote: req.Quote}
	if err := agent.CheckPrdFact(fact, words); err != nil {
		httpx.WriteError(w, http.StatusUnprocessableEntity, err.Error(), "fact_not_said", nil)
		return
	}
	if err := s.store.AddPrdFact(r.Context(), conv.UserID, conv.PrdID, conv.ID, fact, req.Replaces); err != nil {
		s.writeStoreError(w, "add prd fact", err, errMsgs{store.ErrValidation: "too many facts for this PRD"})
		return
	}
	s.writeCoaching(w, r, conv.UserID, conv.PrdID)
}

func (s *Server) handleReviewStream(w http.ResponseWriter, r *http.Request) {
	if conv := s.ownPrdConversation(w, r); conv != nil && s.coachAvailable(w) {
		s.coach.HandleReviewStream(w, r, conv)
	}
}

// handleSaveReview stores what the reviewer found, less what does not hold.
func (s *Server) handleSaveReview(w http.ResponseWriter, r *http.Request) {
	conv := s.ownPrdConversation(w, r)
	if conv == nil {
		return
	}
	var req struct {
		Findings []store.ReviewFinding `json:"findings"`
	}
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	prd, err := s.store.GetPrdForMember(r.Context(), conv.PrdID, conv.UserID)
	if err != nil {
		s.writeStoreError(w, "get prd", err, nil)
		return
	}
	last, err := s.store.LatestPrdReview(r.Context(), conv.UserID, conv.PrdID)
	if err != nil {
		s.writeStoreError(w, "latest review", err, nil)
		return
	}
	var before []store.ReviewFinding
	if last != nil {
		before = last.Findings
	}
	if err := s.store.FinishPrdReview(r.Context(), conv.UserID, conv.ID, agent.CheckReview(req.Findings, prd.Sections, before)); err != nil {
		s.writeStoreError(w, "finish review", err, errMsgs{store.ErrNotFound: "no review is under way"})
		return
	}
	s.writeCoaching(w, r, conv.UserID, conv.PrdID)
}

// handleAnswerFinding is the person's decision: have it fixed, or keep the text.
func (s *Server) handleAnswerFinding(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	prdID, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	var req struct {
		Status string `json:"status"`
	}
	if err := httpx.DecodeJSON(r, &req); err != nil || (req.Status != "fixing" && req.Status != agent.FindingKept) {
		httpx.WriteError(w, http.StatusBadRequest, "status must be fixing or kept", "", nil)
		return
	}
	if err := s.store.AnswerPrdFinding(r.Context(), userID, prdID, r.PathValue("fid"), req.Status); err != nil {
		s.writeStoreError(w, "answer finding", err, nil)
		return
	}
	s.writeCoaching(w, r, userID, prdID)
}
