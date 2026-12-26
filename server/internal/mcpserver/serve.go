package mcpserver

import (
	"context"
	"io"
	"sync/atomic"

	"github.com/mark3labs/mcp-go/mcp"
	"github.com/mark3labs/mcp-go/server"
)

// Serve speaks MCP over in and out until in ends or ctx is cancelled.
//
// Calls run one at a time, in the order sent: two moves in one batch must not
// land swapped. Every call read before the input ended still runs and answers
// (`printf ... | insideout-mcp`); the library would cancel it, perhaps halfway
// through a write. A client's own cancel, and ctx, still stop a call.
func Serve(ctx context.Context, s *server.MCPServer, in io.Reader, out io.Writer) error {
	input := &endMarker{Reader: in}
	s.Use(func(next server.ToolHandlerFunc) server.ToolHandlerFunc {
		return func(callCtx context.Context, req mcp.CallToolRequest) (*mcp.CallToolResult, error) {
			run, cancel := context.WithCancel(context.WithoutCancel(callCtx))
			defer cancel()
			defer context.AfterFunc(ctx, cancel)()
			defer context.AfterFunc(callCtx, func() {
				if !input.ended.Load() {
					cancel()
				}
			})()
			return next(run, req)
		}
	})
	stdio := server.NewStdioServer(s)
	server.WithWorkerPoolSize(1)(stdio)
	return stdio.Listen(ctx, input, out)
}

// endMarker records that the input ended before the library can act on it.
type endMarker struct {
	io.Reader
	ended atomic.Bool
}

func (r *endMarker) Read(p []byte) (int, error) {
	n, err := r.Reader.Read(p)
	if err != nil {
		r.ended.Store(true)
	}
	return n, err
}
