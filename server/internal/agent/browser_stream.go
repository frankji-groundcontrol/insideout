package agent

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"slices"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/httpx"
	"github.com/frankji-groundcontrol/insideout/server/internal/llm"
	"github.com/frankji-groundcontrol/insideout/server/internal/pimsg"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

// maxCallsPerMessage bounds the model calls one user message may lead to. The
// loop runs in the user's browser, so this is the server's only hold on it.
const maxCallsPerMessage = 30

// browserRequest is the body Pi's streamProxy posts. It also names a model and
// options; both are ignored, since the server decides those.
type browserRequest struct {
	Context struct {
		Messages []json.RawMessage `json:"messages"`
	} `json:"context"`
}

// browserCall is one model call, in the provider-neutral shape.
type browserCall struct {
	system string
	tools  []llm.Tool
	msgs   []llm.Message
	prompt string // what the user just said; empty on a follow-up
	isNew  bool   // it ends with something the user said
}

// HandleBrowserStream makes one model call for the agent in the user's browser
// and streams it back as Pi's proxy events. The browser runs the tools and the
// loop; the server holds the key, the limits and the run record.
func (c *Coach) HandleBrowserStream(w http.ResponseWriter, r *http.Request, conversationID, userID, workspaceID uuid.UUID) {
	var req browserRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid request body", "", nil)
		return
	}
	call, err := browserMessages(req.Context.Messages)
	if err != nil {
		httpx.WriteError(w, http.StatusBadRequest, "invalid messages", "", nil)
		return
	}
	unlock, ok := c.dispatch.tryLockConversation(conversationID)
	if !ok {
		httpx.WriteError(w, http.StatusConflict, "a message is already being processed for this conversation", "conversation_busy", nil)
		return
	}
	defer unlock()
	if call.isNew && !c.checkRate(w, r, userID) || !c.checkCircuit(w, r) {
		return
	}
	release, _, ok := c.acquire(w)
	if !ok {
		return
	}
	defer release()
	runID, ok := c.browserRun(w, r, conversationID, userID, workspaceID, call)
	if !ok {
		return
	}
	sse, ok := newSSEWriter(w)
	if !ok {
		httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
		return
	}
	c.streamBrowserCall(r.Context(), &piStream{sse: sse}, userID, runID, call)
}

// browserRun opens the run of a new user message, or finds the one a follow-up
// call belongs to. On false it has answered.
func (c *Coach) browserRun(w http.ResponseWriter, r *http.Request, conversationID, userID, workspaceID uuid.UUID, call *browserCall) (uuid.UUID, bool) {
	if call.isNew {
		run, err := c.store.CreateAIRun(r.Context(), workspaceID, &conversationID, userID, call.prompt)
		if err != nil {
			c.log.Error("create ai run", "error", err)
			httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
			return uuid.Nil, false
		}
		return run.ID, true
	}
	runID, err := c.store.ContinueAIRun(r.Context(), userID, conversationID, maxCallsPerMessage)
	switch {
	case errors.Is(err, store.ErrNotFound):
		httpx.WriteError(w, http.StatusConflict, "send a message first", "no_open_message", nil)
	case errors.Is(err, store.ErrConflict):
		logErr(c.log, "MarkAIRunFailed", c.store.MarkAIRunFailed(r.Context(), userID, runID, "too many model calls for one message"), "run_id", runID)
		httpx.WriteError(w, http.StatusTooManyRequests, "this message took too many steps", "too_many_steps", nil)
	case err != nil:
		c.log.Error("continue ai run", "error", err)
		httpx.WriteError(w, http.StatusInternalServerError, "internal error", "", nil)
	default:
		logErr(c.log, "TouchAIRun", c.store.TouchAIRun(r.Context(), userID, runID), "run_id", runID)
		return runID, true
	}
	return uuid.Nil, false
}

// streamBrowserCall runs the model call and leaves the run open when the model
// asked for a tool: the browser will be back with the result.
func (c *Coach) streamBrowserCall(ctx context.Context, out *piStream, userID, runID uuid.UUID, call *browserCall) {
	callCtx, cancel := context.WithTimeout(ctx, c.turnDeadline)
	defer cancel()
	out.cancel = cancel
	out.send("start", nil)

	started := time.Now()
	turn, err := c.streamer.StreamChat(callCtx, call.system, call.msgs, call.tools, out.text)
	c.recordTelemetry(ctx, runID, "browser", started, turn.Usage, err)
	if err != nil {
		c.recordFailure(ctx, userID, runID, err)
		message, code := c.describeFailure(err)
		if code != "" {
			message = code + ": " + message
		}
		out.send("error", map[string]any{"reason": "error", "errorMessage": message, "usage": piUsage(turn.Usage)})
		return
	}
	persistCtx, done := detachedContext(ctx)
	defer done()
	logErr(c.log, "RecordCircuitResult", c.store.RecordCircuitResult(persistCtx, true), "run_id", runID)
	if turn.ToolCall == nil {
		logErr(c.log, "MarkAIRunSucceeded", c.store.MarkAIRunSucceeded(persistCtx, userID, runID, turn.Text), "run_id", runID)
	}
	out.finish(turn)
}

// piStream writes the events streamProxy (pi-agent-core 1.11.0, proxy.js)
// rebuilds an assistant message from.
type piStream struct {
	sse    *sseWriter
	cancel context.CancelFunc // stops the model call once the browser is gone
	open   bool               // a text block has started
}

func (p *piStream) send(kind string, fields map[string]any) {
	if fields == nil {
		fields = map[string]any{}
	}
	fields["type"] = kind
	if err := p.sse.event(kind, fields); err != nil {
		p.cancel()
	}
}

func (p *piStream) text(delta string) {
	if !p.open {
		p.open = true
		p.send("text_start", map[string]any{"contentIndex": 0})
	}
	p.send("text_delta", map[string]any{"contentIndex": 0, "delta": delta})
}

func (p *piStream) finish(turn llm.Turn) {
	index, reason := 0, "stop"
	if p.open {
		p.send("text_end", map[string]any{"contentIndex": 0})
		index = 1
	}
	if call := turn.ToolCall; call != nil {
		reason = "toolUse"
		args := json.RawMessage(call.Arguments)
		if !strings.HasPrefix(strings.TrimSpace(call.Arguments), "{") || !json.Valid(args) {
			args = json.RawMessage("{}") // the tool's own check then tells the model
		}
		p.send("toolcall_start", map[string]any{"contentIndex": index, "id": call.ID, "toolName": call.Name})
		p.send("toolcall_end", map[string]any{"contentIndex": index, "toolCall": map[string]any{
			"type": "toolCall", "id": call.ID, "name": call.Name, "arguments": args,
		}})
	} else if turn.Truncated {
		reason = "length"
	}
	p.send("done", map[string]any{"reason": reason, "usage": piUsage(turn.Usage)})
}

func piUsage(u llm.Usage) map[string]any {
	return map[string]any{
		"input": u.InputTokens, "output": u.OutputTokens, "cacheRead": 0, "cacheWrite": 0,
		"totalTokens": u.InputTokens + u.OutputTokens,
		"cost":        map[string]int{"input": 0, "output": 0, "cacheRead": 0, "cacheWrite": 0, "total": 0},
	}
}

// browserMessages reads the agent's history into one model call. A provider
// refuses a tool call without its result and the reverse, and both happen after
// a stop or an error, so only matching pairs are sent.
func browserMessages(raw []json.RawMessage) (*browserCall, error) {
	parsed := make([]pimsg.Message, len(raw))
	answered := map[string]bool{}
	for i, r := range raw {
		m, err := pimsg.Parse(r)
		if err != nil {
			return nil, err
		}
		parsed[i] = m
		if m.Role == pimsg.RoleToolResult {
			answered[m.ToolCallID] = true
		}
	}
	call, called := &browserCall{}, map[string]bool{}
	for _, m := range parsed {
		switch {
		case m.Role == pimsg.RoleSystem:
			call.declare(m)
		case m.Role == pimsg.RoleToolResult:
			if called[m.ToolCallID] {
				call.msgs = append(call.msgs, llm.Message{Role: llm.RoleTool, Content: m.Text, ToolCallID: m.ToolCallID})
			}
		case m.Unfinished:
		default:
			if m.Text != "" {
				call.msgs = append(call.msgs, llm.Message{Role: llm.Role(m.Role), Content: m.Text})
			}
			for _, t := range m.ToolCalls {
				if answered[t.ID] {
					called[t.ID] = true
					call.msgs = append(call.msgs, llm.Message{Role: llm.RoleAssistant,
						ToolCall: &llm.ToolCallRequest{ID: t.ID, Name: t.Name, Arguments: t.Arguments}})
				}
			}
		}
	}
	if len(call.msgs) == 0 || call.msgs[len(call.msgs)-1].Role == llm.RoleAssistant {
		return nil, pimsg.ErrInvalid
	}
	if last := call.msgs[len(call.msgs)-1]; last.Role == llm.RoleUser {
		call.isNew, call.prompt = true, strings.ReplaceAll(last.Content, "\x00", "")
	}
	return call, nil
}

// declare applies one system message the way Pi's collapseSystemMessages does:
// text is appended, tools are removed and then added by name.
func (b *browserCall) declare(m pimsg.Message) {
	if b.system != "" && m.Text != "" {
		b.system += "\n\n"
	}
	b.system += m.Text
	for _, t := range append(m.ToolsRemoved, m.ToolsAdded...) {
		b.tools = slices.DeleteFunc(b.tools, func(have llm.Tool) bool { return have.Name == t.Name })
	}
	for _, t := range m.ToolsAdded {
		b.tools = append(b.tools, llm.Tool{Name: t.Name, Description: t.Description, Parameters: t.Parameters})
	}
}
