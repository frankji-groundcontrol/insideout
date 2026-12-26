# 2026-12-26 — Closing the gaps of task management

- **The coach on My Work**, as the [design](../plans/2026-12-26-task-management.md) had it: on the
  project of the open task, or one the person picks, and told which tasks are theirs.
- **An urgent request follows its task** when the task moves or the project gets a new owner.
- **Needs attention** on the dashboard counts late work that nobody started, and opens it.
- **Suggested changes**: the newest three undecided lists show, not one; the list accepted last can
  be undone for a week, not only in the same visit.

Run `insideout migrate` (`20270104100000_notices_follow.sql`) before the new server. `GET
/roadmap/mine` gains `late`; a change list gains `decidedAt`.

The live check found, and this fixes: the coach counted a task that only waits on one of the person's
own as theirs, told someone who may view a project that they can change nothing in it, and offered a
list for somebody else to accept.

Verified: the full Go suite on real PostgreSQL, all Flutter and worker tests, and the coach on My
Work with the real model in Chromium (1500 and 360 px) and WebKit. Playwright's Firefox does not
start on macOS 27, so Firefox is not checked.
