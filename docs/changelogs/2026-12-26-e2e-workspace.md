# 2026-12-26 — Dashboard, workspace, members and ideas after the persona test

## What a user notices

- **Members.** Remove and Leave ask first, say what is lost and how many tasks will have no owner.
  Whoever is removed cannot come back with the old workspace code: it changes. Managers also have a
  New code button in the settings.
- **Deleting a workspace** names it and counts its members, projects and PRDs. The button is only in
  the settings now, no longer on the board.
- **Joining** says "No workspace has this code" or "You are already in this workspace" in the dialog,
  and takes the code in capital letters.
- **Forms keep what was typed.** New workspace, join, new project, edit workspace and edit idea stay
  open with the text and the reason when saving fails.
- **Ideas.** A click on a card opens the idea; only the button converts it. A double click or Enter on
  a slow connection captures once. A text over 80 characters goes whole into the description, and
  its first sentence or first words become the title; a card shows three lines of a title. With more
  than six ideas there is a search and a switch: all, open, converted. A capture clears both, so the
  new idea shows.
- **Dashboard.** What could not be loaded shows a dash and a Retry, not zeros and "Capture your first
  idea". Recent history stands under Start here, without empty space below
  its last row, Create and Join above the workspaces.
- **Phone.** A workspace shows its projects first.
- The task history says that somebody "is no longer in the workspace", since they may have been removed.

## Rollout

Run `insideout migrate` before the new server
([migration](../../server/db/migrations/20270105140000_member_task_counts.sql)). The server goes
before the client.

## Checked

Go tests on real PostgreSQL ([members](../../server/internal/api/member_routes_test.go),
[code](../../server/internal/api/workspace_routes_test.go),
[counts](../../server/internal/store/roadmap_owner_lifecycle_test.go)), Flutter tests for every
point above, and rendered pages at 1440 and 390 pixels.

## Not in here

Nobody is told by a message when their role changes or they are removed: a notice belongs to a task,
PRD or project, and is shown only to members, so this needs a design of its own.
