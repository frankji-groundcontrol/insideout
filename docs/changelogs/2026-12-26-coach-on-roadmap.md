# 2026-12-26 — The coach on the roadmap

The coach now works as the plan's project manager: a bubble on every roadmap page.

## What people see

- Ask it to turn the PRD into tasks, break a task down, say what needs attention, or report.
- It suggests a list of changes; nothing happens until the person accepts, change by change, each
  with its reason and what it rests on. Undo takes the accepted ones back.
- "Needs attention" names what is late, held up or behind the PRD; a tap opens the task.
- After a commit that changed the PRD, one click asks the coach what the plan needs.

## What changed below

- Chats can be about a project (`20270101110000_project_conversations.sql`: run
  `insideout migrate` before the new server).
- Change lists can remove a bare task and set a status. A quote of the person is looked up in the
  chat the list came from.
- MCP has `workspace_members`; an agent gets the members without e-mail addresses.
- Fixed: the first task of a new plan was due at the minute it was made, a week on, and the Progress
  view wrote dates in the server's time zone, so one date could read as two days. Both are plain
  days now.
- Fixed: the action on a message bar had the bar's own color.

## Verified

Go tests on real PostgreSQL, worker tests, Flutter tests. Live with the real server and model: a
changed PRD goal became a fitting list, accepted and undone in the browser at 1500 and 360 px; as
owner and as member; in English and Chinese.

## Limits

- A chat covers one project. [My Work](../../client/lib/features/my_work/my_work_coach.dart)
  uses the open task's project or the only project, and otherwise asks which one.
- The check of the coach's answers is done by a model too. It can miss a made-up fact or mark a
  true one.
- The phone apps show the lists and the check, not the chat.

[Design](../architecture/prd-coach-agent.md#on-the-roadmap) ·
[Plan](../plans/2026-12-26-task-management.md)
