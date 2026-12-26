# 2026-12-26 — Deadlines: the pages

Second part of step 3 of [task management](../plans/2026-12-26-task-management.md), on top of
[the rules](./2026-12-26-agreed-deadlines.md). How it works:
[Deadlines](../architecture/roadmap-tree.md#deadlines).

## What changed

- **Deadlines** (`/deadlines`, from the home page and My Work) lists every unfinished task you
  are in charge of or manage, across workspaces: by date, person or project, and by how close it
  is. What waits for your answer sits on top with its buttons. A task opens its details, and
  Focus opens its own tree.
- A task's details show where its date stands: who set it, whether it is agreed, the first
  agreed date, a suggested one and why. There you agree, accept, keep, suggest or take back.
- The edit form asks why when an agreed date moves, and has no date button when the date is not
  yours to move.
- A mark on the roadmap and in My Work shows a date that waits for your answer.
- My Work counts late days as the server does, in the workspace's time zone. Before, it used
  the device's own day.
- Workspace settings show the time zone, and whoever may edit the workspace can switch it to
  their device's. A workspace created on the web starts in the creator's zone.
- A node's `agreement` gained `waits` and `maySet`.

## Checked

- The Go suite on real PostgreSQL, the Flutter suite, and Chromium at 1500 and 360 px as both
  sides: agree, suggest, accept, the reason for a move, and a time zone switch that made a task
  one day later.

## Limits

- In a browser, only the device's own time zone can be picked. Any other is set with
  `workspace update --time-zone`.
- A workspace created with the CLI or MCP starts in UTC.
- Nobody is told that a date waits for them until they open the app: that is step 4.
