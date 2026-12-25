package pimsg

import (
	"strings"
	"testing"
)

func TestParse(t *testing.T) {
	m, err := Parse([]byte(`{"role":"assistant","stopReason":"toolUse","content":[{"type":"thinking","thinking":"hm"},{"type":"text","text":"Looking."},{"type":"toolCall","id":"c1","name":"bash","arguments":{"command":"ls"}}]}`))
	if err != nil || m.Text != "Looking." || m.Thinking != "hm" || len(m.ToolCalls) != 1 || m.ToolCalls[0].Arguments != `{"command":"ls"}` || m.Unfinished {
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

func TestForStorageDropsThinking(t *testing.T) {
	raw := []byte(`{"role":"assistant","stopReason":"toolUse","content":[{"type":"thinking","thinking":"SECRET PRD"},{"type":"toolCall","id":"c1","name":"bash","arguments":{"command":"ls"}}]}`)
	m, err := Parse(raw)
	if err != nil {
		t.Fatal(err)
	}
	kept, err := ForStorage(raw, m)
	if err != nil || strings.Contains(string(kept), "SECRET") {
		t.Fatalf("kept %s, %v", kept, err)
	}
	if back, err := Parse(kept); err != nil || len(back.ToolCalls) != 1 || back.ToolCalls[0].Arguments != `{"command":"ls"}` {
		t.Fatalf("the saved message reads back as %+v, %v", back, err)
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

func TestParseImages(t *testing.T) {
	const a, b = "11111111-1111-4111-8111-11111111111a", "11111111-1111-4111-8111-11111111111b"
	entry := func(ids ...string) string {
		var out []string
		for _, id := range ids {
			out = append(out, `{"id":"`+id+`","width":1,"height":2}`)
		}
		return `[` + strings.Join(out, ",") + `]`
	}
	parse := func(role, images string) (Message, error) {
		return Parse([]byte(`{"role":"` + role + `","content":[{"type":"text","text":""}],"images":` + images + `}`))
	}
	if m, err := parse("user", entry(b, a)); err != nil || len(m.Images) != 2 || m.Images[0].String() != b {
		t.Fatalf("two pictures parsed as %+v, %v", m, err)
	}
	if m, err := parse("assistant", entry(a)); err != nil || m.Images != nil {
		t.Fatalf("a reply's images parsed as %+v, %v; want them ignored", m, err)
	}
	five := []string{a, b}
	for _, last := range "cde" {
		five = append(five, a[:35]+string(last))
	}
	if m, err := parse("user", entry(five[:4]...)); err != nil || len(m.Images) != 4 {
		t.Fatalf("four pictures: %+v, %v", m, err)
	}
	for name, bad := range map[string]string{"five": entry(five...), "twice": entry(a, a), "no id": `[{}]`, "not an id": entry("x"),
		"another spelling": entry(strings.ToUpper(a)), "not a list": `"x"`} {
		if m, err := parse("user", bad); err == nil {
			t.Errorf("%s: accepted as %+v", name, m)
		}
	}
}
