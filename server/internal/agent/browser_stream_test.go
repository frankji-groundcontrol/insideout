package agent

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/google/uuid"

	"github.com/frankji-groundcontrol/insideout/server/internal/llm"
	"github.com/frankji-groundcontrol/insideout/server/internal/store"
)

const (
	piSystem = `{"role":"system","content":"s","toolsAdded":[{"name":"bash","description":"d","parameters":{"type":"object"}}],"timestamp":0}`
	piUser   = `{"role":"user","content":[{"type":"text","text":"find onboarding"}],"timestamp":1}`
	piCall   = `{"role":"assistant","stopReason":"toolUse","content":[{"type":"text","text":"Looking."},{"type":"toolCall","id":"c1","name":"bash","arguments":{"command":"ls"}}]}`
	piResult = `{"role":"toolResult","toolCallId":"c1","toolName":"bash","content":[{"type":"text","text":"a.md"}],"isError":false}`
)

type browserWorld struct {
	c              *Coach
	st             *store.Store
	conv, user, ws uuid.UUID
}

func newBrowserWorld(t *testing.T, chat func(string, func(string)) (llm.Turn, error)) browserWorld {
	t.Helper()
	st := newTestStore(t)
	_, ex := seedConversation(t, st)
	conv, err := st.GetConversationForOwner(context.Background(), ex.conversationID, ex.actorID)
	if err != nil {
		t.Fatal(err)
	}
	return browserWorld{New(st, fakeStreamer{chat: chat}, discardLog()), st, conv.ID, conv.UserID, conv.WorkspaceID}
}

func (b browserWorld) post(messages ...string) *httptest.ResponseRecorder {
	rec := httptest.NewRecorder()
	body := fmt.Sprintf(`{"model":{"id":"ignored"},"context":{"messages":[%s]},"options":{}}`, strings.Join(append([]string{piSystem}, messages...), ","))
	b.c.HandleBrowserStream(rec, httptest.NewRequest(http.MethodPost, "/", strings.NewReader(body)), b.conv, b.user, b.ws)
	return rec
}

// piEvents reads the data lines the way Pi's streamProxy does.
func piEvents(t *testing.T, rec *httptest.ResponseRecorder) (kinds []string, last map[string]any) {
	t.Helper()
	for _, line := range strings.Split(rec.Body.String(), "\n") {
		if data, ok := strings.CutPrefix(line, "data: "); ok {
			last = nil
			if err := json.Unmarshal([]byte(data), &last); err != nil {
				t.Fatalf("event %q: %v", data, err)
			}
			kinds = append(kinds, last["type"].(string))
		}
	}
	return kinds, last
}

func (b browserWorld) messagesCharged(t *testing.T) int {
	t.Helper()
	rl, err := b.st.CheckRateLimit(context.Background(), b.user)
	if err != nil {
		t.Fatal(err)
	}
	return rl.CurrentCount
}

func TestBrowserStream_AToolLoopIsOneMessage(t *testing.T) {
	calls := 0
	b := newBrowserWorld(t, func(_ string, onDelta func(string)) (llm.Turn, error) {
		calls++
		if calls == 1 {
			onDelta("Look")
			onDelta("ing.")
			return llm.Turn{Text: "Looking.", ToolCall: &llm.ToolCallRequest{ID: "c1", Name: "bash", Arguments: `{"command":"ls"}`}}, nil
		}
		onDelta("Done.")
		return llm.Turn{Text: "Done.", Usage: llm.Usage{InputTokens: 7, OutputTokens: 2}}, nil
	})

	kinds, last := piEvents(t, b.post(piUser))
	if got := strings.Join(kinds, " "); got != "start text_start text_delta text_delta text_end toolcall_start toolcall_end done" || last["reason"] != "toolUse" {
		t.Fatalf("first call sent %q ending %v", got, last)
	}
	kinds, last = piEvents(t, b.post(piUser, piCall, piResult))
	if got := strings.Join(kinds, " "); got != "start text_start text_delta text_end done" || last["reason"] != "stop" || last["usage"].(map[string]any)["totalTokens"] != 9.0 {
		t.Fatalf("follow-up sent %q ending %v", got, last)
	}
	if n := b.messagesCharged(t); n != 1 {
		t.Fatalf("a message with one tool step was charged %d times, want 1", n)
	}
	// The message is answered, so another follow-up has nothing to belong to.
	if rec := b.post(piUser, piCall, piResult); rec.Code != http.StatusConflict || !strings.Contains(rec.Body.String(), "no_open_message") {
		t.Fatalf("a follow-up to an answered message: %d %s", rec.Code, rec.Body)
	}
}

func TestBrowserStream_StopsAMessageThatNeverEnds(t *testing.T) {
	b := newBrowserWorld(t, func(string, func(string)) (llm.Turn, error) {
		return llm.Turn{ToolCall: &llm.ToolCallRequest{ID: "c1", Name: "bash", Arguments: `not json`}}, nil
	})
	b.post(piUser)
	for i := 2; i <= maxCallsPerMessage; i++ {
		if rec := b.post(piUser, piCall, piResult); rec.Code != http.StatusOK {
			t.Fatalf("call %d: %d %s", i, rec.Code, rec.Body)
		}
	}
	if rec := b.post(piUser, piCall, piResult); rec.Code != http.StatusTooManyRequests || !strings.Contains(rec.Body.String(), "too_many_steps") {
		t.Fatalf("call %d: %d %s", maxCallsPerMessage+1, rec.Code, rec.Body)
	}
}

func TestBrowserStream_LimitsNewMessagesAndReportsFailures(t *testing.T) {
	b := newBrowserWorld(t, func(string, func(string)) (llm.Turn, error) {
		return llm.Turn{}, fmt.Errorf("%w: SECRET provider body", llm.ErrProviderConfig)
	})
	rec := b.post(piUser)
	kinds, last := piEvents(t, rec)
	if strings.Join(kinds, " ") != "start error" || !strings.HasPrefix(last["errorMessage"].(string), "provider_config: ") || strings.Contains(rec.Body.String(), "SECRET") {
		t.Fatalf("a failed call sent %s", rec.Body)
	}
	for range 9 {
		b.post(piUser)
	}
	if rec := b.post(piUser); rec.Code != http.StatusTooManyRequests || !strings.Contains(rec.Body.String(), "app_throttle") {
		t.Fatalf("the 11th message in a minute: %d %s", rec.Code, rec.Body)
	}
}

func TestBrowserMessages_SendsOnlyMatchingToolPairs(t *testing.T) {
	stopped := `{"role":"assistant","stopReason":"aborted","content":[{"type":"text","text":"half"},{"type":"toolCall","id":"c2","name":"bash","arguments":{}}]}`
	orphan := `{"role":"toolResult","toolCallId":"c2","content":"late"}`
	silent := `{"role":"assistant","stopReason":"error","content":[{"type":"text","text":""}]}`
	noResult := `{"role":"assistant","stopReason":"toolUse","content":[{"type":"toolCall","id":"c3","name":"bash","arguments":{}}]}`
	var raw []json.RawMessage
	more := `{"role":"system","content":"more","toolsRemoved":[{"name":"bash"}],"toolsAdded":[{"name":"read"}]}`
	for _, m := range []string{piSystem, more, piUser, piCall, piResult, stopped, orphan, silent, noResult, `{"role":"user","content":"go on"}`} {
		raw = append(raw, json.RawMessage(m))
	}
	call, err := browserMessages(raw)
	if err != nil || !call.isNew || call.prompt != "go on" {
		t.Fatalf("%+v, %v", call, err)
	}
	if call.system != "s\n\nmore" || len(call.tools) != 1 || call.tools[0].Name != "read" {
		t.Fatalf("system %q, tools %+v", call.system, call.tools)
	}
	var got []string
	for _, m := range call.msgs {
		got = append(got, string(m.Role)+":"+m.Content+m.ToolCallID)
	}
	if s := strings.Join(got, "|"); s != "user:find onboarding|assistant:Looking.|tool:a.mdc1|assistant:half\n\n[interrupted]|user:go on" {
		t.Fatalf("messages sent to the model: %s", s)
	}
	for _, m := range call.msgs {
		if m.ToolCall != nil && m.ToolCall.ID != "c1" {
			t.Fatalf("an unanswered tool call was sent: %+v", m)
		}
	}
	for _, bad := range [][]json.RawMessage{nil, {json.RawMessage(piUser), json.RawMessage(`{"role":"assistant","content":"x"}`)}, {json.RawMessage(piResult)}} {
		if _, err := browserMessages(bad); err == nil {
			t.Errorf("%s was accepted", bad)
		}
	}
}

func TestBrowserStream_SaysWhenAnAnswerWasCutOff(t *testing.T) {
	b := newBrowserWorld(t, func(string, func(string)) (llm.Turn, error) {
		return llm.Turn{Truncated: true}, nil // a tool call over the cap leaves nothing else
	})
	rec := b.post(piUser)
	if kinds, last := piEvents(t, rec); strings.Join(kinds, " ") != "start text_start text_delta text_end done" || last["reason"] != "length" || !strings.Contains(rec.Body.String(), "ask me to continue") {
		t.Fatalf("a cut-off answer sent %s", rec.Body)
	}
}
