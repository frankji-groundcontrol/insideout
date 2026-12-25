package agent

import (
	"context"
	"errors"
	"net/http"
	"net/url"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/llm"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

const (
	maxWebCallsPerMessage = 10
	maxWebQuery           = 300     // characters: a query is a few words, not a text about the person
	maxWebPage            = 100_000 // characters
)

type webRequest struct {
	Query string `json:"query"`
	URL   string `json:"url"`
}

// valid wants a query or an address, not both.
func (q webRequest) valid() bool {
	if q.URL == "" {
		return strings.TrimSpace(q.Query) != "" && utf8.RuneCountInString(q.Query) <= maxWebQuery
	}
	u, err := url.Parse(q.URL)
	return err == nil && q.Query == "" && len(q.URL) <= 2048 && (u.Scheme == "https" || u.Scheme == "http") && u.Hostname() != "" && u.User == nil
}

// HandleWeb searches the web or reads a page for the agent in the browser. It
// is part of the message being answered: not charged, but limited.
func (c *Coach) HandleWeb(w http.ResponseWriter, r *http.Request, conv *store.AgentConversation) {
	if c.Web == nil {
		httpx.WriteError(w, http.StatusServiceUnavailable, "this server cannot search the web", "web_off", nil)
		return
	}
	var req webRequest
	if err := httpx.DecodeJSON(r, &req); err != nil || !req.valid() {
		httpx.WriteError(w, http.StatusBadRequest, "give a short query or a web address", "", nil)
		return
	}
	// One at a time, so that the count below holds.
	unlock, ok := c.dispatch.tryLockConversation(uuid.NewSHA1(conv.ID, []byte("web")))
	if !ok {
		httpx.WriteError(w, http.StatusConflict, "another search is still running: wait for it", "conversation_busy", nil)
		return
	}
	defer unlock()
	runID, err := c.store.WebAIRun(r.Context(), conv.UserID, conv.ID, maxWebCallsPerMessage)
	switch {
	case errors.Is(err, store.ErrNotFound):
		httpx.WriteError(w, http.StatusConflict, "no message is being answered", "no_open_message", nil)
		return
	case errors.Is(err, store.ErrConflict):
		httpx.WriteError(w, http.StatusTooManyRequests, "no more searches for this message: go on with what you have", "too_many_steps", nil)
		return
	case err != nil:
		c.log.Error("web ai run", "error", err)
		httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
		return
	}
	started := time.Now()
	answer, err := c.askWeb(r.Context(), req)
	c.recordTelemetry(r.Context(), runID, "web", started, llm.Usage{}, err)
	switch {
	case errors.Is(err, llm.ErrPageUnreadable):
		httpx.WriteError(w, http.StatusUnprocessableEntity, "this page cannot be read: try another one", "page_unreadable", nil)
	case err != nil:
		c.log.Error("web", "run_id", runID, "error", err)
		httpx.WriteError(w, http.StatusBadGateway, "the web search did not answer", "web_failed", nil)
	default:
		httpx.WriteJSON(w, http.StatusOK, answer)
	}
}

func (c *Coach) askWeb(ctx context.Context, req webRequest) (any, error) {
	if req.URL == "" {
		found, err := c.Web.Search(ctx, req.Query)
		return map[string]any{"results": append([]llm.WebResult{}, found...)}, err
	}
	page, err := c.Web.Read(ctx, req.URL)
	if err == nil && utf8.RuneCountInString(page.Content) > maxWebPage {
		page.Content = string([]rune(page.Content)[:maxWebPage]) + "\n[cut]"
	}
	return page, err
}
