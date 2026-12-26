# 2026-12-26 — Tasks linked to the PRD section they come from

First part of step 5 of [task management](../plans/2026-12-26-task-management.md), asked for
by the owner: "allow PRD information linked with nodes on tree". How it works:
[PRD links](../architecture/roadmap-tree.md#prd-links).

## What changed

- A task can name one PRD section. Cards, Canvas boxes and My Work rows carry a mark; the
  task's details, and a button on a task opened as its own tree, show the committed text.
- When a later commit changes that text, the mark stands out and the details show both
  versions, with "Mark as checked".
- The node menu has "PRD section…" to link, change or remove. The PRD page lists the tasks
  under each section, and opens at a section from a link.
- Building a roadmap from a PRD links the drafted tasks by itself.
- Someone who cannot open the PRD sees no link, no mark and no text.
- API: `prdSection` and `prdId` on `PATCH /roadmap/{id}`, `GET /roadmap/{id}/prd`,
  `GET /prds/{id}/tasks`. CLI: `roadmap update --prd-section`, `roadmap prd`,
  `roadmap prd-tasks`. MCP: `roadmap_update`, `roadmap_prd`, `prd_tasks`. `SKILL.md` tells an
  agent to read the text before it works on a task.
- Migration `20261229100000_task_prd_link.sql`: run `insideout migrate` before starting a
  server with this code. Existing tasks stay unlinked.

## Checked

- Go and Flutter suites, on real PostgreSQL; the migrations from an empty schema.
- With the real model: a build of a small PRD linked 15 of 16 drafted tasks, all to sections
  that fit; a second commit marked the three that came from the changed one.
- In Chromium, at 1500 and 360 px, as the PRD's owner and as someone it is hidden from.

## Limits

- A drafted breakdown of a task does not copy its parent's link.
- The Progress view's items carry no mark.
