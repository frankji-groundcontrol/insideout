# 2026-12-26 — My Work: one tree of your own tasks

Step 1 of [task management](../plans/2026-12-26-task-management.md).

## Added

- **`/my-work`**, opened from "My work" on the dashboard: every task the person is
  in charge of, across projects, as a tree that unfolds in place to any depth.
- Two more angles: **By date** (late, today and tomorrow, next 7 days, later, no
  date) and **Waiting on others** (your tasks held up by someone else's, with the name).
- A title opens the task's details beside the tree, or alone on a phone, with the
  roadmap's own menu to edit, add a sub-task or delegate. The address holds the open
  task. **Focus** opens it as its own full tree.
- A folded branch says how many late tasks are inside it.

## Fixed

- The dock was 12 px too wide for a 360 px phone, on every page. It now scales to fit.

## Notes

- No server or database change. The page reads `GET /roadmap/mine` and one roadmap
  per project.
- Here a task is late once its due day has ended, by the device's calendar. The
  dashboard and roadmap still use the server's rule, noon UTC on the due day, so for
  some hours the two can differ. Step 3 brings both to one rule.

## Verified

- Widget and unit tests; Chromium against a real server and PostgreSQL: desktop,
  360 px phone, light, dark, English and Chinese.
