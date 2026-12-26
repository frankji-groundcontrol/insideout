# 2026-12-26 — Commit dates, one question before a delete, and pages that notice they closed

## What you notice

- **A synced commit shows its own date.** A project's updates say "Committed 3 days ago · Synced by
  Olive · just now"; evidence shows the day of the commit. The author's name stands in the update, as
  before. Commits synced earlier have no date, and evidence does not name the author: neither was stored.
  The CLI and MCP reads carry the date as `committedAt`.
- **Deleting a branch asks once.** The question names the sub-tasks, the finished tasks and the evidence
  that go. A second one comes only when work was recorded while the first stood open. The command line
  and other callers are still refused without `--force`.
- **An open project or PRD page** says so when it was closed to you or deleted: within half a minute, or
  when you come back to its tab. PRD text you had not saved stays there, with a Copy button. A page under
  an open dialog waits until the dialog is closed.

## How it works

Migration `20270106140000_commit_dates.sql` adds `committed_at` to `roadmap_evidence` and
`project_updates`. `GET /roadmap/{nid}/branch` answers the counts of the 409
`roadmap_delete_has_history`. The rest is in [page access](../architecture/page-access.md) and
[roadmap tree](../architecture/roadmap-tree.md).

## How it was checked

- `commit_dates_test.go` (a sync by hand, a push, a push without a readable date) and
  `rv5_discard_history_test.go` (the counts, and who may read them), on real PostgreSQL. GitHub is an
  in-process stand-in there; no real repository was synced.
- `still_open_test.dart`, `roadmap_delete_history_test.dart`, `evidence_and_sync_test.dart`.
- Walked in the merged app, except the commit dates: that needs a real GitHub repository.
