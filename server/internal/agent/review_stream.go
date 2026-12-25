package agent

import (
	"context"
	"errors"
	"net/http"
	"time"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

const (
	maxReviewsPerDay         = 10
	maxReviewCallsPerMessage = 12 // of up to two reviews
)

// HandleReviewStream makes one model call for the reviewer the browser runs
// beside the coach. A review has its own daily limit and is not charged as a
// message; its calls are recorded on the last one.
func (c *Coach) HandleReviewStream(w http.ResponseWriter, r *http.Request, conv *store.AgentConversation) {
	if c.streamer.Model() == templateModelID {
		httpx.WriteError(w, http.StatusServiceUnavailable, "AI coaching is offline on this server", "coach_offline", nil)
		return
	}
	call := readBrowserCall(w, r)
	if call == nil {
		return
	}
	unlock, ok := c.dispatch.tryLockConversation(uuid.NewSHA1(conv.ID, []byte("review")))
	if !ok {
		httpx.WriteError(w, http.StatusConflict, "this PRD is already being reviewed", "conversation_busy", nil)
		return
	}
	defer unlock()
	if !c.checkCircuit(w, r) {
		return
	}
	release, _, ok := c.acquire(w)
	if !ok {
		return
	}
	defer release()
	runID, ok := c.reviewRun(w, r, conv, call.isNew)
	if !ok {
		return
	}
	sse, ok := newSSEWriter(w)
	if !ok {
		httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
		return
	}
	defer sse.keepAlive(browserPingEvery)()
	c.streamReviewCall(r.Context(), &piStream{sse: sse}, runID, call)
}

// reviewRun finds the run to record the call on and, for a new review, counts
// it. On false it has answered.
func (c *Coach) reviewRun(w http.ResponseWriter, r *http.Request, conv *store.AgentConversation, isNew bool) (uuid.UUID, bool) {
	runID, err := c.store.ReviewAIRun(r.Context(), conv.UserID, conv.ID, maxReviewCallsPerMessage)
	switch {
	case errors.Is(err, store.ErrNotFound):
		httpx.WriteError(w, http.StatusConflict, "send a message first", "no_open_message", nil)
		return uuid.Nil, false
	case errors.Is(err, store.ErrConflict):
		httpx.WriteError(w, http.StatusTooManyRequests, "too many review steps for one message", "too_many_steps", nil)
		return uuid.Nil, false
	case err == nil && isNew:
		err = c.store.StartPrdReview(r.Context(), conv.UserID, conv.PrdID, conv.ID, maxReviewsPerDay)
		if errors.Is(err, store.ErrConflict) {
			httpx.WriteError(w, http.StatusTooManyRequests, "no more reviews today", "review_limit", nil)
			return uuid.Nil, false
		}
	}
	if err != nil {
		c.log.Error("review ai run", "error", err)
		httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
		return uuid.Nil, false
	}
	return runID, true
}

func (c *Coach) streamReviewCall(ctx context.Context, out *piStream, runID uuid.UUID, call *browserCall) {
	callCtx, cancel := context.WithTimeout(ctx, c.turnDeadline)
	defer cancel()
	out.cancel = cancel
	out.send("start", nil)
	started := time.Now()
	turn, err := c.streamer.StreamChat(callCtx, call.system, call.msgs, call.tools, out.text)
	c.recordTelemetry(ctx, runID, "review", started, turn.Usage, err)
	c.recordCircuit(ctx, err)
	if err != nil {
		c.log.Error("review call", "run_id", runID, "error", err)
		c.sendFailure(out, turn.Usage, err)
		return
	}
	out.finish(turn)
}
