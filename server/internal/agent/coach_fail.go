package agent

import (
	"context"
	"errors"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/llm"
)

// ErrLoopInternal marks a failure of our own coach loop (the tool-iteration cap,
// a store read mid-turn) as opposed to anything the provider did. It is not a
// provider-health signal, so it never feeds the circuit breaker.
var ErrLoopInternal = errors.New("agent: internal loop failure")

// countsAgainstCircuit reports whether a failed turn says something about the
// provider's health. The breaker is one global row, so only such failures may
// feed it: a config problem, a refused answer, an oversized context, a client
// that went away, or our own loop failing is not provider load. Anything
// unclassified (a transport error, an unexpected status) still counts.
func countsAgainstCircuit(err error) bool {
	switch {
	case errors.Is(err, ErrLoopInternal), errors.Is(err, llm.ErrContextLength),
		errors.Is(err, llm.ErrProviderConfig), errors.Is(err, llm.ErrContentRefusal),
		errors.Is(err, context.Canceled):
		return false
	}
	return true
}

// failTurn records a failed turn and tells the client. A client that went away
// is told nothing.
func (c *Coach) failTurn(ctx context.Context, userID uuid.UUID, runID uuid.UUID, loopErr error, sse *sseWriter) {
	c.recordFailure(ctx, userID, runID, loopErr)
	if message, code := c.describeFailure(loopErr); message != "" {
		sse.errorEvent(message, code)
	}
}

// recordFailure persists the terminal ai_runs state and, when the error says
// something about the provider, the circuit result. Cleanup runs on a context
// detached from the (possibly already-canceled) request context, same
// reasoning as the HandleMessage defer.
func (c *Coach) recordFailure(ctx context.Context, userID uuid.UUID, runID uuid.UUID, loopErr error) {
	cleanupCtx, cancel := detachedContext(ctx)
	defer cancel()
	logErr(c.log, "MarkAIRunFailed", c.store.MarkAIRunFailed(cleanupCtx, userID, runID, loopErr.Error()), "run_id", runID)
	if countsAgainstCircuit(loopErr) {
		logErr(c.log, "RecordCircuitResult", c.store.RecordCircuitResult(cleanupCtx, false), "run_id", runID)
	}
}

// describeFailure classifies loopErr per the taxonomy (§5.2) into what the
// client is told, logging what it is not. Both are empty for a client that went
// away.
func (c *Coach) describeFailure(loopErr error) (message, code string) {
	switch {
	case errors.Is(loopErr, llm.ErrProviderRateLimited):
		return "AI provider is rate limited", "anthropic_rate_limit"
	case errors.Is(loopErr, llm.ErrProviderTransient):
		c.log.Error("agent loop: provider transient error", "error", loopErr)
		return "internal error", ""
	case errors.Is(loopErr, llm.ErrContextLength):
		return "conversation too long — snapshot and start a fresh session", "context_length"
	case errors.Is(loopErr, llm.ErrProviderConfig):
		// The provider's own text (up to 4 KiB of its response body) stays in
		// the log and ai_runs; the wire carries a fixed message like every
		// other failure class.
		c.log.Error("agent loop: provider configuration error", "error", loopErr)
		return "AI provider is misconfigured - contact the operator", "provider_config"
	case errors.Is(loopErr, llm.ErrContentRefusal):
		return "the model declined to respond", "content_refusal"
	case errors.Is(loopErr, llm.ErrUpstreamStall):
		// The provider went silent and the idle watchdog killed the stream
		// while the client was still connected — a hung upstream, not a
		// disconnect. Counts against the circuit breaker, and the still-there
		// user gets an honest error instead of a silently dead bubble.
		c.log.Error("agent loop: upstream stream stalled (idle watchdog)", "error", loopErr)
		return "AI provider stopped responding — try again", "upstream_stall"
	case errors.Is(loopErr, context.Canceled):
		// Client disconnected. No circuit result — routine, not provider health.
		return "", ""
	default:
		// Unclassified errors and ErrLoopInternal: logged at Error, nothing
		// specific for the client.
		c.log.Error("agent loop", "error", loopErr)
		return "internal error", ""
	}
}
