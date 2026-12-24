package pimsg

import (
	"strings"
	"testing"
)

func TestParse(t *testing.T) {
	m, err := Parse([]byte(`{"role":"assistant","stopReason":"toolUse","content":[{"type":"thinking","thinking":"hm"},{"type":"text","text":"Looking."},{"type":"toolCall","id":"c1","name":"bash","arguments":{"command":"ls"}}]}`))
	if err != nil || m.Text != "Looking." || len(m.ToolCalls) != 1 || m.ToolCalls[0].Arguments != `{"command":"ls"}` || m.Unfinished {
		t.Fatalf("assistant message parsed as %+v, %v", m, err)
	}
	if m, err = Parse([]byte(`{"role":"user","content":"hello"}`)); err != nil || m.Text != "hello" {
		t.Fatalf("plain user message parsed as %+v, %v", m, err)
	}
	for _, bad := range []string{
		`{"role":"system","content":"x","sections":{"a":"b"}}`, `{"role":"developer","content":"x"}`,
		`{"role":"user"}`, `{"role":"toolResult","content":"x"}`, `[]`, `null`,
		`{"role":"user","content":[{"type":"image","data":"x"}]}`,
		`{"role":"user","content":[{"type":"toolCall","id":"a","name":"b"}]}`,
	} {
		if m, err := Parse([]byte(bad)); err == nil {
			t.Errorf("%s was accepted as %+v", bad, m)
		}
	}
}

func TestForStorageDropsToolOutput(t *testing.T) {
	raw := []byte(`{"role":"toolResult","toolCallId":"c1","toolName":"bash","isError":false,"content":[{"type":"text","text":"SECRET PRD"}],"details":{"copy":"SECRET PRD"},"extra":"SECRET PRD"}`)
	m, err := Parse(raw)
	if err != nil {
		t.Fatal(err)
	}
	kept, err := ForStorage(raw, m)
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(kept), "SECRET") {
		t.Fatalf("tool output was kept: %s", kept)
	}
	if back, err := Parse(kept); err != nil || back.ToolCallID != "c1" {
		t.Fatalf("the saved result does not read back: %+v, %v", back, err)
	}
}
