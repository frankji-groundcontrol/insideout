package agent

import (
	"errors"
	"net/http"
	"sync"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/llm"
	"github.com/google/uuid"
)

// preflight is the first gate an LLM call passes, before any work: the per-user
// rate limit, then the circuit breaker. On refusal the response is already
// written as plain JSON (the preserved 429/503 contract, see
// docs/plans/2026-07-20-go-rewrite/03-agents.md §4) and it returns false.
func (c *Coach) preflight(w http.ResponseWriter, r *http.Request, userID uuid.UUID) bool {
	return c.checkRate(w, r, userID) && c.checkCircuit(w, r)
}

func (c *Coach) checkRate(w http.ResponseWriter, r *http.Request, userID uuid.UUID) bool {
	rl, err := c.store.CheckRateLimit(r.Context(), userID)
	if err != nil {
		c.log.Error("check rate limit", "error", err)
		httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
		return false
	}
	if !rl.Allowed {
		httpx.WriteError(w, http.StatusTooManyRequests, "Rate limit exceeded", "app_throttle", map[string]interface{}{
			"retryAfterSeconds": rl.RetryAfterSeconds, "currentCount": rl.CurrentCount, "maxRequests": rl.MaxRequests,
		})
		return false
	}
	return true
}

func (c *Coach) checkCircuit(w http.ResponseWriter, r *http.Request) bool {
	circuit, err := c.store.CheckCircuit(r.Context())
	if err != nil {
		c.log.Error("check circuit", "error", err)
		httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
		return false
	}
	if !circuit.Allowed {
		httpx.WriteError(w, http.StatusServiceUnavailable, "AI service temporarily unavailable", "circuit_open", map[string]interface{}{
			"retryAfterSeconds": circuit.RetryAfterSeconds, "circuitState": circuit.State,
		})
		return false
	}
	return true
}

// acquire takes one of the global concurrent-provider-call permits, answering
// 503 when none frees up within queueWait.
func (c *Coach) acquire(w http.ResponseWriter) (release func(), waited, ok bool) {
	release, waited, ok = c.dispatch.acquirePermit()
	if !ok {
		httpx.WriteError(w, http.StatusServiceUnavailable, "AI service is busy, try again shortly", "circuit_open", map[string]interface{}{
			"retryAfterSeconds": int(c.queueWait.Seconds()),
		})
	}
	return release, waited, ok
}

// Admit gates an LLM call that is not a coach turn (the roadmap planner) with
// what a coach turn passes: the per-user rate limit, the circuit breaker and a
// dispatch permit. It also opens an ai_runs row, the limiter's counting source:
// without one the call would pass the check yet never count toward it. On
// refusal the response is already written and ok is false; otherwise the caller
// calls done with the call's error (nil on success). done is idempotent — the
// first call wins — so the caller may defer it and still call it on the normal
// path: a planner that panics past both must not leak its permit.
func (c *Coach) Admit(w http.ResponseWriter, r *http.Request, workspaceID, userID uuid.UUID, label string) (done func(error), ok bool) {
	if !c.preflight(w, r, userID) {
		return nil, false
	}
	release, _, ok := c.acquire(w)
	if !ok {
		return nil, false
	}
	run, err := c.store.CreateAIRun(r.Context(), workspaceID, nil, userID, label)
	if err != nil {
		release()
		c.log.Error("create ai run", "error", err)
		httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
		return nil, false
	}
	var once sync.Once
	return func(callErr error) {
		once.Do(func() {
			defer release()
			ctx, cancel := detachedContext(r.Context())
			defer cancel()
			if callErr == nil {
				logErr(c.log, "MarkAIRunSucceeded", c.store.MarkAIRunSucceeded(ctx, userID, run.ID, ""), "run_id", run.ID)
				logErr(c.log, "RecordCircuitResult", c.store.RecordCircuitResult(ctx, true), "run_id", run.ID)
				return
			}
			logErr(c.log, "MarkAIRunFailed", c.store.MarkAIRunFailed(ctx, userID, run.ID, callErr.Error()), "run_id", run.ID)
			// Only a provider-health signal feeds the breaker; a plan the model
			// botched, or a client that went away, is not provider load.
			if errors.Is(callErr, llm.ErrProviderRateLimited) || errors.Is(callErr, llm.ErrProviderTransient) || errors.Is(callErr, llm.ErrUpstreamStall) {
				logErr(c.log, "RecordCircuitResult", c.store.RecordCircuitResult(ctx, false), "run_id", run.ID)
			}
		})
	}, true
}
