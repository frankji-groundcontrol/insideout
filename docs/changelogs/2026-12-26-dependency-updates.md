# 2026-12-26 — Dependency updates

The ten open Dependabot updates in one branch: `mcp-go` 0.32 → 1.9, `golang-jwt` 5.4, `x/crypto`
0.61, `x/term` 0.49, `go_router` 16 → 18, `provider` 6.1.6, and the setup-go, setup-java,
setup-python and flutter actions. The client and the rest of the server needed no code change.

`mcp-go` 1.9 behaves differently in three ways, and
[`serve.go`](../../server/internal/mcpserver/serve.go) and `session_withhold.go` keep ours:

- It cancels running calls when the input ends. Calls already read now still run and answer
  (`printf … | insideout-mcp`); a client's own cancel and a stop signal do stop them.
- It runs five calls at once. Ours stay one at a time, in the order sent.
- Its tool filter blocks the call too, with "not found". The sign-in tools leave only the list, so
  a call still gets the refusal that says what to do.

Tool schemas without required inputs now say `"required": []`; the golden files follow.

Verified: the full Go suite on real PostgreSQL, all Flutter tests, a piped session of the built
`insideout-mcp` against a live server, and the web app in Chromium. The changed GitHub Actions did
not run: CI is off.
