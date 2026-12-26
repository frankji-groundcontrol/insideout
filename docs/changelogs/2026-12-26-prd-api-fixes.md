# 2026-12-26 — PRD history, conversations and exports

## What changed

- [BUG-032](../issues/2026-12-26-bug-032-prd-commit-permissions.md): a reader
  attempting to commit now gets 403, and a hidden PRD returns 404. Workspace
  admins can commit a teammate's draft without gaining permission to take
  standalone snapshots. The [store](../../server/internal/store/prd_commits.go)
  creates the commit and its revision in one transaction.
- PRD-only draft, facts, review, streaming review and legacy message writes
  reject project chats with 404. Permission errors describe the required
  page access. Project chat history and PRD search remain available.
- [Audience guidance](../../server/internal/audienceview/locale.go) and
  [exports](../../server/internal/export/locale.go) accept an optional locale
  through REST, [CLI and MCP](../usage/cli-mcp-and-guidance.md).
  Generated text defaults to English. Chinese headings and explanations
  preserve the original document text. The [print renderer](../../server/internal/export/print_markdown.go)
  formats Markdown with Goldmark, escapes raw HTML and renders image
  descriptions without fetching remote images.

## Rollout and checks

Back up the database and run `insideout migrate` before starting the new
server. The [migration](../../server/db/migrations/20270105120000_prd_admin_commit.sql)
permits only the revision matching that admin's commit. Deploy the server
before the corresponding client update.

`go test -count=1 ./...` passed in `server` against PostgreSQL with separate
owner and app roles. The [API journeys](../../server/internal/api/prd_journeys_test.go)
and [CLI and MCP tests](../../server/cmd/insideout/contract_prd_language_test.go)
cover refused writes, successful commits, conversation boundaries and both
languages. Live PRD, review and legacy message streams delivered incremental
text and completed. The local service migration and policy were verified.
