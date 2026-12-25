package agent

import (
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/frankji-groundcontrol/insideout/server/internal/llm"
)

func TestSummaryStream_IsNotChargedButBounded(t *testing.T) {
	var fail error
	b := newBrowserWorld(t, func(_ string, onDelta func(string)) (llm.Turn, error) {
		if fail != nil {
			return llm.Turn{}, fail
		}
		onDelta("Notes.")
		return llm.Turn{Text: "Notes."}, nil
	})
	summarise := func() *httptest.ResponseRecorder {
		rec := httptest.NewRecorder()
		body := fmt.Sprintf(`{"context":{"messages":[%s,%s]}}`, piSystem, piUser)
		b.c.HandleSummaryStream(rec, httptest.NewRequest(http.MethodPost, "/", strings.NewReader(body)), b.conv, b.user)
		return rec
	}
	if rec := summarise(); rec.Code != http.StatusConflict {
		t.Fatalf("a summary before any message: %d %s", rec.Code, rec.Body)
	}
	b.post(piUser)
	kinds, last := piEvents(t, summarise())
	if last["reason"] != "stop" || !strings.Contains(strings.Join(kinds, " "), "text_delta") {
		t.Fatalf("events %v, last %v", kinds, last)
	}
	fail = fmt.Errorf("%w: SECRET", llm.ErrContentRefusal)
	if rec := summarise(); strings.Contains(rec.Body.String(), "SECRET") || !strings.Contains(rec.Body.String(), `"type":"error"`) {
		t.Fatalf("a failed summary: %s", rec.Body)
	}
	fail = nil
	for range maxSummaryCallsPerMessage - 2 {
		summarise()
	}
	if rec := summarise(); rec.Code != http.StatusTooManyRequests {
		t.Fatalf("call %d: %d, want a refusal", maxSummaryCallsPerMessage+1, rec.Code)
	}
	if n := b.messagesCharged(t); n != 1 {
		t.Fatalf("%d messages charged, want 1", n)
	}
	b.post(piUser) // the next message brings new calls
	if rec := summarise(); rec.Code != http.StatusOK {
		t.Fatalf("after another message: %d %s", rec.Code, rec.Body)
	}
	if _, err := b.st.ContinueAIRun(context.Background(), b.user, b.conv, 1); err == nil {
		t.Fatal("a finished message was reopened")
	}
}

func TestCheckStream_KeepsTheToolAndIsNotCharged(t *testing.T) {
	b := newBrowserWorld(t, func(_ string, _ func(string)) (llm.Turn, error) {
		return llm.Turn{ToolCall: &llm.ToolCallRequest{ID: "t", Name: "report", Arguments: `{"lines":[]}`}}, nil
	})
	check := func() *httptest.ResponseRecorder {
		rec := httptest.NewRecorder()
		body := fmt.Sprintf(`{"context":{"messages":[%s,%s]}}`, piSystem, piUser)
		b.c.HandleCheckStream(rec, httptest.NewRequest(http.MethodPost, "/", strings.NewReader(body)), b.conv, b.user)
		return rec
	}
	if rec := check(); rec.Code != http.StatusConflict {
		t.Fatalf("a check before any message: %d %s", rec.Code, rec.Body)
	}
	b.post(piUser)
	if _, last := piEvents(t, check()); last["reason"] != "toolUse" {
		t.Fatalf("last event %v", last)
	}
	for range maxCheckCallsPerMessage - 1 {
		check()
	}
	if rec := check(); rec.Code != http.StatusTooManyRequests {
		t.Fatalf("call %d: %d, want a refusal", maxCheckCallsPerMessage+1, rec.Code)
	}
	if n := b.messagesCharged(t); n != 1 {
		t.Fatalf("%d messages charged, want 1", n)
	}
}
