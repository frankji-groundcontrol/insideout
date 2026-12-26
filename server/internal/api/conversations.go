package api

import (
	"context"
	"errors"
	"io"
	"net/http"
	"slices"
	"strings"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
	"github.com/google/uuid"
)

func (s *Server) registerConversationRoutes(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/v1/conversations/{id}", s.requireAuth(s.handleGetConversation))
	mux.HandleFunc("GET /api/v1/conversations/{id}/messages", s.requireAuth(s.handleListConversationMessages))
	mux.HandleFunc("POST /api/v1/conversations/{id}/messages", s.requireAuth(s.handleSendConversationMessage))
	mux.HandleFunc("POST /api/v1/conversations/{id}/stage", s.requireAuth(s.handleConfirmConversationStage))
	mux.HandleFunc("POST /api/v1/conversations/{id}/stage/decline", s.requireAuth(s.handleDeclineConversationStage))
	mux.HandleFunc("POST /api/v1/prds/{id}/conversation", s.requireAuth(s.handleStartPrdConversation))
}

type conversationView struct {
	ID          string `json:"id"`
	WorkspaceID string `json:"workspaceId"`
	// A chat is about a PRD or about a project's plan; the other id is absent.
	PrdID     string `json:"prdId,omitempty"`
	ProjectID string `json:"projectId,omitempty"`
	Stage     string `json:"stage"`
	// PendingStage is the proposal waiting for the person's confirmation —
	// the client renders it as proposed, never as current (USER-01).
	PendingStage string `json:"pendingStage,omitempty"`
	Status       string `json:"status"`
	// Locale is the language the coach speaks here ('en' / 'zh'), chosen
	// at creation; the agent package selects its prompts from it.
	Locale    string `json:"locale"`
	UpdatedAt string `json:"updatedAt"`
	// Title is the person's own name for the chat, else taken from its first message.
	Title string `json:"title"`
	// Match is where a search found its first word in the chat.
	Match         string `json:"match,omitempty"`
	LastMessageAt string `json:"lastMessageAt"`
	// SeesImages is whether the coach can look at pictures; if not, the page says so.
	SeesImages bool `json:"seesImages"`
	// CriticSkipped is why a critic pass did not run, when one was skipped
	// (contention, critic-output-failure); CriticRounds is how many did. A skip
	// opens the finalize gate, so the confirm card reads these to say that no
	// review ran rather than imply one (rv4-AIDEV-02).
	CriticSkipped string `json:"criticSkipped,omitempty"`
	CriticRounds  int    `json:"criticRounds"`
	// PendingResolutions are the finding resolutions the coach parked: the
	// person's confirmation applies them, so the confirm card lists them
	// (rv4-AIDEV-03).
	PendingResolutions []pendingResolutionView `json:"pendingResolutions,omitempty"`
}

func (s *Server) conversationResponse(c store.AgentConversation) conversationView {
	view := conversationView{
		ID: c.ID.String(), WorkspaceID: c.WorkspaceID.String(),
		Stage: c.Stage, Status: c.Status, Locale: c.Locale, UpdatedAt: c.UpdatedAt.Format(timeLayout),
		Title: chatTitle(c), Match: c.Match, LastMessageAt: c.LastMessageAt.Format(timeLayout),
		SeesImages: s.cfg.AIImages,
	}
	if c.ProjectID != uuid.Nil {
		view.ProjectID = c.ProjectID.String()
	} else {
		view.PrdID = c.PrdID.String()
	}
	applyConversationMeta(&view, c.Meta)
	return view
}

func (s *Server) handleGetConversation(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	cid, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	conv, err := s.store.GetConversationForOwner(r.Context(), cid, userID)
	if err != nil {
		s.writeStoreError(w, "get conversation", err, errMsgs{store.ErrNotFound: "conversation not found"})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, s.conversationResponse(*conv))
}

type startConversationRequest struct {
	// Locale is the app locale the client coaches in ('en-US', 'zh-CN',
	// ...); the store canonicalizes it. Absent stays zh — the language
	// every pre-locale conversation already coached in.
	Locale string `json:"locale"`
}

// handleStartPrdConversation starts the caller's own coach conversation on a
// PRD, or returns the one they already have. GET /prds/{id}/conversation only
// ever finds the caller's (conversations are owner-only) and ConvertIdea makes
// just the converter's, so this is how any other author or admin gets one.
func (s *Server) handleStartPrdConversation(w http.ResponseWriter, r *http.Request) {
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
	conv, created, err := s.store.EnsureConversationForPrd(r.Context(), userID, pid, req.Locale)
	if err != nil {
		s.writeStoreError(w, "start prd conversation", err, errMsgs{
			store.ErrNotFound:  "PRD not found",
			store.ErrForbidden: "only the author or a workspace admin can coach this PRD",
		})
		return
	}
	status := http.StatusOK
	if created {
		status = http.StatusCreated
	}
	httpx.WriteJSON(w, status, s.conversationResponse(*conv))
}

type messageView struct {
	ID        string `json:"id"`
	Role      string `json:"role"`
	Content   string `json:"content"`
	CreatedAt string `json:"createdAt"`
	// Sources are the other PRDs the coach read for this reply.
	Sources []store.MessageSource `json:"sources,omitempty"`
	// Changes are what the coach wrote into the PRD for this reply.
	Changes []store.PrdWrite `json:"changes,omitempty"`
	// Images are the pictures the person sent with it.
	Images []store.AgentImage `json:"images,omitempty"`
}

func (s *Server) handleListConversationMessages(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	cid, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	if _, err := s.store.GetConversationForOwner(r.Context(), cid, userID); err != nil {
		s.writeStoreError(w, "get conversation", err, errMsgs{store.ErrNotFound: "conversation not found"})
		return
	}

	msgs, err := s.store.ListAgentMessages(r.Context(), userID, cid)
	if err != nil {
		s.writeStoreError(w, "list messages", err, nil)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, transcript(msgs))
}

// transcript is what the chat shows of the stored messages: no tool results,
// and no assistant row that only carries a tool call, which would be an empty
// bubble (F22). What such a step read or wrote is shown under the reply it led
// to, or by itself when no reply followed: both are always shown.
func transcript(msgs []store.AgentMessage) []messageView {
	views := make([]messageView, 0, len(msgs))
	var step *messageView // the last step that read or wrote something and said nothing
	flush := func() {
		if step != nil {
			views = append(views, *step)
			step = nil
		}
	}
	for _, m := range msgs {
		if m.Role == "tool" {
			continue
		}
		v := messageView{ID: m.ID.String(), Role: m.Role, Content: m.Content, CreatedAt: m.CreatedAt.Format(timeLayout), Sources: m.Sources, Changes: m.Changes, Images: m.Images}
		if m.Role != "assistant" {
			flush()
			views = append(views, v)
			continue
		}
		if step != nil {
			for _, src := range v.Sources {
				if !slices.Contains(step.Sources, src) {
					step.Sources = append(step.Sources, src)
				}
			}
			v.Sources = step.Sources
			v.Changes = append(step.Changes, v.Changes...)
			step = nil
		}
		if v.Content != "" {
			views = append(views, v)
		} else if len(v.Sources)+len(v.Changes) > 0 {
			step = &v
		}
	}
	flush()
	return views
}

type sendMessageRequest struct {
	Content string `json:"content"`
}

// handleSendConversationMessage validates ownership and the message body,
// then hands off to the Coach implementation to stream the SSE reply —
// the actual agent loop lives in internal/agent (P4), kept out of the api
// package so api has no LLM-library dependency.
func (s *Server) handleSendConversationMessage(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	cid, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}

	conv, err := s.store.GetConversationForOwner(r.Context(), cid, userID)
	if err != nil {
		s.writeStoreError(w, "get conversation", err, errMsgs{store.ErrNotFound: "conversation not found"})
		return
	}
	if conv.Status != "active" {
		httpx.WriteError(w, http.StatusConflict, "this conversation has ended", "conversation_ended", nil)
		return
	}

	var req sendMessageRequest
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	req.Content = strings.TrimSpace(req.Content)
	if req.Content == "" {
		httpx.WriteError(w, http.StatusBadRequest, "content is required", "", nil)
		return
	}
	if tooLong(req.Content, 10_000) {
		httpx.WriteError(w, http.StatusBadRequest, "message too long", "message_too_long", map[string]interface{}{"maxLength": 10000})
		return
	}

	if s.coach == nil {
		httpx.WriteError(w, http.StatusServiceUnavailable, "coach is not configured", "", nil)
		return
	}
	s.coach.HandleMessage(w, r, cid.String(), userID.String(), conv.WorkspaceID.String(), req.Content)
}

type confirmStageRequest struct {
	Stage string `json:"stage"`
}

// handleConfirmConversationStage writes a stage the coach proposed and
// the person accepted. Declining never calls this, so the row stays.
func (s *Server) handleConfirmConversationStage(w http.ResponseWriter, r *http.Request) {
	// A closure, not the method value: a nil coach must still answer 400 to a
	// bad body before it is reached.
	s.answerStage(w, r, "confirm", func(ctx context.Context, actorID, conversationID uuid.UUID, stage string) error {
		return s.coach.ConfirmStage(ctx, actorID, conversationID, stage)
	})
}

// handleDeclineConversationStage is the person's "not yet" to a proposed
// stage. It clears the proposal and what was parked with it, so a reload does
// not bring the card back and no later confirm applies it (rv4-CLOSE-03).
func (s *Server) handleDeclineConversationStage(w http.ResponseWriter, r *http.Request) {
	s.answerStage(w, r, "decline", s.store.DeclineConversationStage)
}

// answerStage is what confirm and decline share: the body names the proposed
// stage, a stage that is not waiting is a 409, and the answer is the
// conversation as stored.
func (s *Server) answerStage(w http.ResponseWriter, r *http.Request, verb string, answer func(ctx context.Context, actorID, conversationID uuid.UUID, stage string) error) {
	userID, _ := UserID(r.Context())
	cid, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	var req confirmStageRequest
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	req.Stage = strings.TrimSpace(req.Stage)
	if req.Stage == "" {
		httpx.WriteError(w, http.StatusBadRequest, "stage is required", "", nil)
		return
	}
	// Kept on purpose: no stage waiting is a 409 conflict, not a 404.
	err := answer(r.Context(), userID, cid, req.Stage)
	if errors.Is(err, store.ErrNotFound) {
		httpx.WriteError(w, http.StatusConflict, "that stage is not waiting for confirmation", "", nil)
		return
	}
	if err != nil {
		s.writeStoreError(w, verb+" conversation stage", err, nil)
		return
	}
	conv, err := s.store.GetConversationForOwner(r.Context(), cid, userID)
	if err != nil {
		s.writeStoreError(w, "get conversation after "+verb, err, nil)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, s.conversationResponse(*conv))
}
