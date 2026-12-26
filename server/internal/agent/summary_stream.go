package agent

import (
	"context"
	"errors"
	"net/http"
	"time"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/llm"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// Bounds on the calls between two messages that are not charged. The browser
// writes their prompts.
const (
	maxSummaryCallsPerMessage = 10
	maxCheckCallsPerMessage   = 60 // eight sections, each mended twice, with some to spare
)

// sideCall is a kind of model call beside the conversation.
type sideCall struct {
	kind string // in ai_run_events, and part of its lock
	many bool   // several at once: a draft is checked in parts, side by side
	run  func(context.Context, uuid.UUID, uuid.UUID, int) (uuid.UUID, error)
	max  int
}

// HandleCheckStream makes one model call for the agent in the browser that
// compares a draft with what the person said (client/coach_agent/src/proof.js).
func (c *Coach) HandleCheckStream(w http.ResponseWriter, r *http.Request, conversationID, userID uuid.UUID) {
	c.handleSide(w, r, conversationID, userID, sideCall{"check", true, c.store.CheckAIRun, maxCheckCallsPerMessage})
}

// HandleSummaryStream makes one model call for the notes that the agent in the
// browser keeps of a long conversation. It is not charged as a message but
// recorded on the last one, and the person may go on talking meanwhile.
func (c *Coach) HandleSummaryStream(w http.ResponseWriter, r *http.Request, conversationID, userID uuid.UUID) {
	c.handleSide(w, r, conversationID, userID, sideCall{"summary", false, c.store.SummaryAIRun, maxSummaryCallsPerMessage})
}

func (c *Coach) handleSide(w http.ResponseWriter, r *http.Request, conversationID, userID uuid.UUID, side sideCall) {
	if c.streamer.Model() == templateModelID {
		httpx.WriteError(w, http.StatusServiceUnavailable, "AI coaching is offline on this server", "coach_offline", nil)
		return
	}
	call := readBrowserCall(w, r)
	if call == nil {
		return
	}
	if !side.many {
		unlock, ok := c.dispatch.tryLockConversation(sideLock(conversationID, side.kind))
		if !ok {
			httpx.WriteError(w, http.StatusConflict, "a "+side.kind+" is already under way for this conversation", "conversation_busy", nil)
			return
		}
		defer unlock()
	}
	runID, err := side.run(r.Context(), userID, conversationID, side.max)
	switch {
	case errors.Is(err, store.ErrNotFound):
		httpx.WriteError(w, http.StatusConflict, "send a message first", "no_open_message", nil)
		return
	case errors.Is(err, store.ErrConflict):
		httpx.WriteError(w, http.StatusTooManyRequests, "too many "+side.kind+" calls for one message", "too_many_steps", nil)
		return
	case err != nil:
		c.log.Error(side.kind+" ai run", "error", err)
		httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
		return
	}
	if !c.checkCircuit(w, r) {
		return
	}
	release, _, ok := c.acquire(w)
	if !ok {
		return
	}
	defer release()
	if !c.addPictures(w, r, userID, conversationID, call) { // a check looks at them too
		return
	}
	sse, ok := newSSEWriter(w)
	if !ok {
		httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
		return
	}
	defer sse.keepAlive(browserPingEvery)()
	ctx := r.Context()
	if side.many {
		ctx = llm.WithEffort(ctx, call.effort)
	}
	c.streamSideCall(ctx, &piStream{sse: sse}, runID, call, side.kind)
}

func (c *Coach) streamSideCall(ctx context.Context, out *piStream, runID uuid.UUID, call *browserCall, kind string) {
	callCtx, cancel := context.WithTimeout(ctx, c.turnDeadline)
	defer cancel()
	out.cancel = cancel
	out.send("start", nil)
	started := time.Now()
	turn, err := c.streamer.StreamChat(callCtx, call.system, call.msgs, call.tools, out.text)
	c.recordTelemetry(ctx, runID, kind, started, turn.Usage, err)
	c.recordCircuit(ctx, err)
	if err != nil {
		c.log.Error(kind+" call", "run_id", runID, "error", err)
		c.sendFailure(out, turn.Usage, err)
		return
	}
	out.finish(turn)
}

// recordCircuit tells the circuit breaker how such a call went.
func (c *Coach) recordCircuit(ctx context.Context, err error) {
	if err != nil && !countsAgainstCircuit(err) {
		return
	}
	ctx, cancel := detachedContext(ctx)
	defer cancel()
	logErr(c.log, "RecordCircuitResult", c.store.RecordCircuitResult(ctx, err == nil))
}

// sideLock is a lock of its own: the conversation goes on meanwhile.
func sideLock(conversationID uuid.UUID, kind string) uuid.UUID {
	return uuid.NewSHA1(conversationID, []byte(kind))
}
