# 2026-12-26 — Dates two sides agree on: the rules and their API

First part of step 3 of [task management](../plans/2026-12-26-task-management.md). The pages
follow. How it works: [Deadlines](../architecture/roadmap-tree.md#deadlines).

## What changed

- A date is agreed between the person in charge of a task and whoever manages what it hangs
  from. An agreed date moves from above only, with a reason, and has to be agreed again. The
  person in charge suggests another with a reason; the date in force stays meanwhile. The
  first agreed date is kept.
- A task is late once its due day is over in the workspace's time zone, which admins set.
  Before, a date turned overdue at noon UTC of its own day.
- High risk now means due today or tomorrow. Before, it was the next 48 hours.
- API: `GET /deadlines`, `POST /roadmap/{id}/deadline`, `deadlineReason` on
  `PATCH /roadmap/{id}`, `daysLeft` and `agreement` on every node, `timeZone` on workspaces.
  CLI: `deadlines`, `roadmap deadline`, `roadmap update --deadline-reason`,
  `workspace update --time-zone`. MCP: `deadlines`, `roadmap_deadline_suggest`,
  `roadmap_update(deadline_reason)`, `workspace_update(time_zone)`. `SKILL.md` tells an agent
  to suggest a date, never to agree to one.
- Migration `20261230100000_deadline_agreements.sql`: run `insideout migrate` before starting a
  server with this code. Dates set before carry no agreement and ask for none.

## Checked

- The Go suite on real PostgreSQL, with every step from both sides, the refusals, a handover,
  and a day that is over in one time zone but not in another; the migrations from an empty schema.

## Limits

- The web shows none of this yet. Someone who moves a date that is not theirs alone to move
  sees the server's refusal.
- A new workspace starts in UTC until its time zone is set.
