# 2026-12-26 — Who can open a page: the rule and its API

Step 2 of [task management](../plans/2026-12-26-task-management.md), first half. How it
works: [page access](../architecture/page-access.md). The pages to use it come next.

## Added

- A project, PRD or task can be **restricted** to named people, at view, edit or manage,
  for that page alone or for everything below it.
- Everything reads by the same rule in the database: lists, search, export, the feed, the
  coach, the CLI and agents.
- The **workspace owner** can hand the workspace to another member.

## Changed

- **Ideas are private to their author.** Before, a workspace admin could open or drop a
  member's idea by its address.
- The workspace owner cannot be demoted or removed, and hands over before leaving. The
  error `last_admin` is now `workspace_owner`.
- Someone given edit on a project can change its details and its tasks, not only its owner
  and managers.
- Totals, progress and link checks count tasks the reader cannot see.

## Upgrade

- Run `insideout migrate`: three new migrations. Nothing is restricted to begin with, so
  people see what they saw before, except ideas.
- A workspace whose creator has left or is no longer an admin gets its longest-standing
  admin as owner.

## Verified

- All Go tests on real PostgreSQL, with new ones for every read of a page someone may not
  open and for raw SQL. Every migration replayed from an empty schema.
- A plain member lists a 656-task project in about 42 ms.
