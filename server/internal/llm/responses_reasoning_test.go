package llm

import (
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

// A thinking model (deepseek-flash) wants its reasoning back with each tool
// call, and answers 400 for a call without one that it does not remember.
func TestResponses_ReasoningGoesBackWithItsToolCall(t *testing.T) {
	var sent []string // the reasoning in each request, in order
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var body struct {
			Input []struct {
				Type    string `json:"type"`
				Content any    `json:"content"`
			} `json:"input"`
		}
		if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
			t.Error(err)
		}
		var reasoning, calls int
		var all strings.Builder
		for _, item := range body.Input {
			switch item.Type {
			case "": // the text said before the call
				if item.Content == "Looking." && reasoning == calls {
					calls++ // an assistant turn of its own, without reasoning
				}
			case "reasoning":
				reasoning++
				b, _ := json.Marshal(item.Content)
				all.Write(b)
			case "function_call":
				calls++
			}
		}
		sent = append(sent, all.String())
		if reasoning < calls {
			w.WriteHeader(http.StatusBadRequest)
			io.WriteString(w, `{"error":{"type":"invalid_request_error","message":"The `+"`reasoning_text`"+` in the thinking mode must be passed back to the API."}}`)
			return
		}
		w.Header().Set("Content-Type", "text/event-stream")
		io.WriteString(w, sseData(`{"type":"response.reasoning_text.delta","delta":"look "}`, `{"type":"response.reasoning_text.delta","delta":"first"}`,
			rCall, rArgs("fc_1", `{}`), rEnd("response.completed", "completed")))
	}))
	defer srv.Close()
	s := rvAgentStreamer(t, srv)
	ask := []Message{{Role: RoleUser, Content: "hi"}}
	turn, err := s.StreamChat(t.Context(), "sys", ask, []Tool{rvAgentTool}, nil)
	if err != nil || turn.ToolCall == nil || turn.ToolCall.Reasoning != "look first" {
		t.Fatalf("turn = %+v, %v", turn, err)
	}
	step := func(call ToolCallRequest) []Message {
		return append(ask, Message{Role: RoleAssistant, Content: "Looking.", ToolCall: &call}, Message{Role: RoleTool, Content: "ok", ToolCallID: call.ID})
	}
	sent = nil
	if _, err := s.StreamChat(t.Context(), "sys", step(*turn.ToolCall), []Tool{rvAgentTool}, nil); err != nil || len(sent) != 1 || !strings.Contains(sent[0], "look first") {
		t.Fatalf("follow-up sent %q, %v, want its own reasoning at once", sent, err)
	}
	sent = nil
	restored := ToolCallRequest{ID: "old", Name: "get_prd", Arguments: "{}"}
	if _, err := s.StreamChat(t.Context(), "sys", step(restored), []Tool{rvAgentTool}, nil); err != nil || len(sent) != 2 || !strings.Contains(sent[1], "not kept") {
		t.Fatalf("a restored call sent %q, %v, want one retry that says the reasoning was not kept", sent, err)
	}
}
