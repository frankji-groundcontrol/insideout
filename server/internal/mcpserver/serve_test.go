package mcpserver

import (
	"bufio"
	"context"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

// More calls than the library runs at once, then the input ends at once: each
// is answered, and the API sees them in the order sent.
func TestCallsBeforeTheEndOfInputAreAnsweredInOrder(t *testing.T) {
	var paths []string
	api := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		time.Sleep(10 * time.Millisecond)
		paths = append(paths, r.URL.Path)
		w.Write([]byte(`{}`))
	}))
	t.Cleanup(api.Close)
	var lines []string
	for i := 1; i <= 12; i++ {
		lines = append(lines, toolCall(i, "roadmap_move", fmt.Sprintf(`{"node_id":"n%02d","position":0}`, i)))
	}
	for id, r := range drive(t, api.URL, lines) {
		if r.Result.IsError {
			t.Errorf("call %d: %+v", id, r.Result)
		}
	}
	if len(paths) != 12 {
		t.Fatalf("the API saw %d calls, want 12: %q", len(paths), paths)
	}
	for i, p := range paths {
		if !strings.Contains(p, fmt.Sprintf("n%02d", i+1)) {
			t.Fatalf("call %d reached %s, out of order: %q", i+1, p, paths)
		}
	}
}

// A client's cancel, and the end of the process's context after the input
// ended, both stop a call that is waiting for the API.
func TestServeStillStopsACall(t *testing.T) {
	for _, how := range []string{"client cancel", "signal after the input ended"} {
		t.Run(how, func(t *testing.T) {
			began := make(chan struct{}, 1)
			api := httptest.NewServer(http.HandlerFunc(func(_ http.ResponseWriter, r *http.Request) {
				io.Copy(io.Discard, r.Body)
				began <- struct{}{}
				select {
				case <-r.Context().Done():
				case <-time.After(5 * time.Second):
				}
			}))
			t.Cleanup(api.Close)
			ctx, stop := context.WithCancel(context.Background())
			defer stop()
			in, send := io.Pipe()
			out, answers := io.Pipe()
			go func() { Serve(ctx, Build(api.URL), in, answers); answers.Close() }()
			fmt.Fprintln(send, toolCall(1, "roadmap_move", `{"node_id":"n1","position":0}`))
			<-began
			start := time.Now()
			if how == "client cancel" {
				fmt.Fprintln(send, `{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":1}}`)
			} else {
				send.Close()
				time.Sleep(100 * time.Millisecond)
				stop()
			}
			line, _ := bufio.NewReader(out).ReadString('\n')
			if took := time.Since(start); took > 2*time.Second || !strings.Contains(line, "canceled") {
				t.Errorf("after %v the answer was %q, want a cancelled call", took, line)
			}
			send.Close()
		})
	}
}
