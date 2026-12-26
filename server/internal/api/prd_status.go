package api

import (
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
	"github.com/google/uuid"
)

type updateStatusRequest struct {
	Status string `json:"status"`
	// UpdatedAt of the PRD as the caller read it. Given, a PRD changed since is
	// refused with prd_changed.
	UpdatedAt *time.Time `json:"updatedAt"`
	// Reason says why, with a rejection only.
	Reason string `json:"reason"`
}

// maxRejectReason bounds the reason: the author reads it whole in a notice.
const maxRejectReason = 500

var validPrdStatuses = map[string]bool{"draft": true, "reviewing": true, "approved": true, "rejected": true}

func (s *Server) handleUpdatePrdStatus(w http.ResponseWriter, r *http.Request) {
	userID, _ := UserID(r.Context())
	pid, ok := pathUUID(w, r, "id")
	if !ok {
		return
	}
	var req updateStatusRequest
	if err := httpx.DecodeJSON(r, &req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	if !validPrdStatuses[req.Status] {
		httpx.WriteError(w, http.StatusBadRequest, "status must be draft, reviewing, approved or rejected", "", nil)
		return
	}
	req.Reason = strings.TrimSpace(req.Reason)
	if req.Reason != "" && req.Status != "rejected" {
		httpx.WriteError(w, http.StatusBadRequest, "reason goes with status rejected only", "", nil)
		return
	}
	if tooLong(req.Reason, maxRejectReason) {
		httpx.WriteError(w, http.StatusBadRequest, fmt.Sprintf("reason is too long (max %d characters)", maxRejectReason), "field_too_long", nil)
		return
	}
	readAt, ok := s.agentReadsPrd(w, r, userID, pid)
	if !ok {
		return
	}
	if req.UpdatedAt != nil {
		readAt = req.UpdatedAt
	}

	prd, err := s.store.UpdatePrdStatus(r.Context(), userID, pid, req.Status, readAt, req.Reason)
	if err != nil {
		s.writeStoreError(w, "update prd status", err, errMsgs{
			store.ErrNotFound:  "PRD not found",
			store.ErrForbidden: "you don't have permission for this transition",
		})
		return
	}
	httpx.WriteJSON(w, http.StatusOK, prdResponse(*prd))
}

// agentReadsPrd refuses an agent token a PRD that is approved: a person approved
// that text, so an agent proposes a change to it. For any other PRD it returns
// when the PRD was last written, and the write names that time: an approval in
// between refuses it. Nil for a person.
func (s *Server) agentReadsPrd(w http.ResponseWriter, r *http.Request, userID, prdID uuid.UUID) (*time.Time, bool) {
	if !isAgentToken(r) {
		return nil, true
	}
	prd, err := s.store.GetPrdForMember(r.Context(), prdID, userID)
	if err != nil {
		s.writeStoreError(w, "get prd", err, errMsgs{store.ErrNotFound: "PRD not found"})
		return nil, false
	}
	if prd.Status == "approved" {
		httpx.WriteError(w, http.StatusForbidden,
			"this PRD is approved, so an agent may not change it or its status; file a proposal (propose) for a person to decide", "prd_approved", nil)
		return nil, false
	}
	return &prd.UpdatedAt, true
}
