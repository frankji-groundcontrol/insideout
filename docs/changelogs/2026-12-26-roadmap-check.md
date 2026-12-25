# 2026-12-26 — The roadmap check

First part of step 6 of [task management](../plans/2026-12-26-task-management.md), the coach as
project manager. How it works: [Check](../architecture/roadmap-tree.md#check).

## What changed

- `GET /projects/{id}/check` lists what needs attention in a plan, or in one branch of it
  (`?root=`): late tasks, blocked ones, those whose PRD text changed, those with no date and
  those nobody was given. CLI `roadmap check`, MCP `roadmap_check`.
- The findings are plain rules over stored facts. No model takes part, so nothing in the list can
  be invented.
- `SKILL.md` tells an agent to start from the check and report its findings as they are.

## Checked

- The Go suite on real PostgreSQL, with a test of every rule.

## Limits

- The web does not show it yet: it comes with the coach on the roadmap.
