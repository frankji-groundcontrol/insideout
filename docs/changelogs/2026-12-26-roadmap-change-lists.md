# 2026-12-26 — Change lists: suggest a plan, accept it change by change

Second part of step 6 of [task management](../plans/2026-12-26-task-management.md), the coach as
project manager. How it works: [Change lists](../architecture/roadmap-tree.md#change-lists).

## What changed

- The coach or an agent hands in a list of changes to a plan (add, edit, move, wait on), each
  with its reason and its source. Nothing changes until the person it is for accepts, and they
  accept change by change.
- The server refuses a list that quotes what the PRD does not say, or asks for something the
  person could not do themselves. It names every problem at once.
- Accepted changes land together or not at all, and can be undone while nobody has touched them.
- API: `GET` and `POST /projects/{id}/changes`, `POST /changes/{id}/decision` and `/undo`. CLI
  `roadmap propose`, `changes`, `decide`, `undo`. MCP `roadmap_propose`, `roadmap_changes`.
  `SKILL.md` has a part "Working as project manager".
- Migration `20270101100000_roadmap_change_lists.sql`: run `insideout migrate` before starting a
  server with this code.

## Checked

- The Go suite on real PostgreSQL: a branch added in one list, a list refused for seven reasons,
  a decision that fails and leaves nothing behind, undo, and undo refused once work has gathered.
  The migrations from an empty schema.

## Limits

- The web does not show change lists yet: they come with the coach on the roadmap.
- A list cannot delete a task or change its status.
- The server cannot check the words a list says the person used; they see the quote and judge.
