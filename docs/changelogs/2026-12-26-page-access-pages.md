# 2026-12-26 — Permissions: the pages

Step 2 of [task management](../plans/2026-12-26-task-management.md), second half, on the
[rule and its API](./2026-12-26-page-access.md).

- **Access** on a project, a PRD and a task (in its menu), for whoever manages the page:
  who can open it and why, "only named people" or follow the page above, and each person's
  level and reach. A change is saved as it is made; a refusal shows in the dialog.
- **A lock** marks a restricted project, PRD or task.
- **A blocker you may not open** reads "Restricted task", with who is in charge and its date,
  on the Canvas, in Progress, on My Work and in the link picker.
- **A project you may only see tasks of** says so and leads to them; the board shows it as
  "Shared in part".
- **Editing follows the level.** Someone let in to edit gets the edit controls of a project,
  its tasks or a PRD, coach included. A reader of a PRD no longer sees Save or an editable
  section that the server would refuse.
- **Workspace settings** name the owner, managers and members. The owner can hand the
  workspace over; someone who leaves lands on the dashboard.
- **Fixed:** the feed showed `project.updateKind.node_delegated` in place of a label.

Checked: Flutter tests, and Chromium with two people at 1500 px and 360 px. Not checked
in Safari or Firefox.
