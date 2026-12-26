# 2026-12-26 — People and workspaces: messages about your place, and the code for managers

Decisions 5 and 7 of the [choices](../plans/2026-12-26-owner-choices.md).

- **You read what happened to your place in a workspace**: another role, the workspace handed to you,
  removed, or the workspace deleted. It comes in Alerts and the bell, also when you are outside now,
  with the workspace's name and who did it. It opens the workspace only where you can still go.
  The CLI and MCP show it too. No email.
- **Only managers get the workspace code.** Everyone else reads which managers to ask for it.
- **The code changes when somebody leaves** or deletes their account, as it did when somebody was removed.
  The question before leaving says so.

Run `insideout migrate` (`20270106120000_membership_notices.sql`) before the new server. Reload open
browser tabs: a page from before the update cannot read alerts that hold one of the new messages. The API keeps
`code` for everyone, empty for a member. See [alerts](../architecture/alerts.md#somebodys-place-in-a-workspace)
and [page access](../architecture/page-access.md#workspace-owner).

Checked with Go tests on real PostgreSQL (every way in and out, from both sides), Flutter tests of the
alerts, workspace and settings pages, and the repository checks. Not walked in a browser yet.
