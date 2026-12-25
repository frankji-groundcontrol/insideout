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

// maxSummaryCallsPerMessage bounds the summary calls between two messages. They
// are not charged, and the browser writes their prompt.
const maxSummaryCallsPerMessage = 10

// HandleSummaryStream makes one model call for the notes that the agent in the
// browser keeps of a long conversation. It is not charged as a message but
// recorded on the last one, and the person may go on talking meanwhile.
func (c *Coach) HandleSummaryStream(w http.ResponseWriter, r *http.Request, conversationID, userID uuid.UUID) {
	if c.streamer.Model() == templateModelID {
		httpx.WriteError(w, http.StatusServiceUnavailable, "AI coaching is offline on this server", "coach_offline", nil)
		return
	}
	call := readBrowserCall(w, r)
	if call == nil {
		return
	}
	unlock, ok := c.dispatch.tryLockConversation(notesLock(conversationID))
	if !ok {
		httpx.WriteError(w, http.StatusConflict, "this conversation is already being summarised", "conversation_busy", nil)
		return
	}
	defer unlock()
	runID, err := c.store.SummaryAIRun(r.Context(), userID, conversationID, maxSummaryCallsPerMessage)
	switch {
	case errors.Is(err, store.ErrNotFound):
		httpx.WriteError(w, http.StatusConflict, "send a message first", "no_open_message", nil)
		return
	case errors.Is(err, store.ErrConflict):
		httpx.WriteError(w, http.StatusTooManyRequests, "too many summaries for one message", "too_many_steps", nil)
		return
	case err != nil:
		c.log.Error("summary ai run", "error", err)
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
	sse, ok := newSSEWriter(w)
	if !ok {
		httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
		return
	}
	c.streamSummaryCall(r.Context(), &piStream{sse: sse}, runID, call)
}

func (c *Coach) streamSummaryCall(ctx context.Context, out *piStream, runID uuid.UUID, call *browserCall) {
	callCtx, cancel := context.WithTimeout(ctx, c.turnDeadline)
	defer cancel()
	out.cancel = cancel
	out.send("start", nil)
	started := time.Now()
	turn, err := c.streamer.StreamChat(callCtx, call.system, call.msgs, nil, out.text)
	c.recordTelemetry(ctx, runID, "summary", started, turn.Usage, err)
	c.recordCircuit(ctx, err)
	if err != nil {
		c.log.Error("summary call", "run_id", runID, "error", err)
		c.sendFailure(out, turn.Usage, err)
		return
	}
	out.finish(turn)
}

// recordCircuit tells the circuit breaker how a summary call went.
func (c *Coach) recordCircuit(ctx context.Context, err error) {
	if err != nil && !countsAgainstCircuit(err) {
		return
	}
	ctx, cancel := detachedContext(ctx)
	defer cancel()
	logErr(c.log, "RecordCircuitResult", c.store.RecordCircuitResult(ctx, err == nil))
}

// notesLock is a lock of its own: a conversation goes on while its notes are made.
func notesLock(conversationID uuid.UUID) uuid.UUID {
	return uuid.NewSHA1(conversationID, []byte("notes"))
}
