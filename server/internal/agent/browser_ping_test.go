package agent

import (
	"regexp"
	"strings"
	"testing"
	"time"

	"github.com/frankji-groundcontrol/insideout/server/internal/llm"
)

// Run with -race: the recorder is not safe for concurrent use, so an unlocked
// ping, or one after the handler has returned, is reported.
func TestBrowserStream_PingsBetweenWholeEvents(t *testing.T) {
	every := browserPingEvery
	browserPingEvery = time.Millisecond
	t.Cleanup(func() { browserPingEvery = every })
	b := newBrowserWorld(t, func(_ string, onDelta func(string)) (llm.Turn, error) {
		for range 200 {
			onDelta("x")
			time.Sleep(200 * time.Microsecond)
		}
		return llm.Turn{Text: "x"}, nil
	})
	rec := b.post(piUser)
	body := rec.Body.String()
	time.Sleep(20 * time.Millisecond)
	if after := rec.Body.String(); after != body {
		t.Fatalf("written after the handler returned: %q", after[len(body):])
	}
	pings := 0
	frame := regexp.MustCompile(`^event: \w+\ndata: \{.*\}$`)
	for _, f := range strings.Split(strings.TrimSuffix(body, "\n\n"), "\n\n") {
		if f == ": ping" {
			pings++
		} else if !frame.MatchString(f) {
			t.Fatalf("a broken frame: %q", f)
		}
	}
	if pings == 0 {
		t.Fatal("no ping was sent")
	}
	if _, last := piEvents(t, rec); last["type"] != "done" {
		t.Fatalf("the stream ended with %v", last)
	}
}
