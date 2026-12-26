# Page access

Who can open and change a project, its PRD and its tasks. Each is a page. Built in
[task management](../plans/2026-12-26-task-management.md), step 2.

## The rule

A person has one level on a page: 0 none, 1 view, 2 edit, 3 manage.

1. Someone outside the workspace has none.
2. The workspace's owner and managers (role `admin`), the project's owner, a PRD's author,
   and whoever is in charge of the task or of one above it, always have manage.
3. Anyone else has the highest grant that reaches the page. A page follows its parent (task
   to task to project; PRD to project, or to the workspace when it has none) and takes the
   grants there that reach below, until a page on the way up is `restricted`.
4. With nothing restricted on the way up, every member may view.

| Level | Allows |
| --- | --- |
| view | Read the page, comment in a project's feed |
| edit | Change it; add, move and delete what is below it; coach a PRD |
| manage | Also restrict it and share it |

Replacing the plan, validating, deciding proposals and the repository stay with the
project's owner and managers (`_is_plan_writer`). Submitting a PRD stays with its author,
approving with managers.

## PRD history

Anyone with view access can read revisions and committed versions. The
following actions also depend on authorship and workspace role. Granting
`manage` on a page alone grants neither write.

| Action | Who can do it |
| --- | --- |
| Save a standalone snapshot | The PRD author |
| Commit a named version | The PRD author or a workspace admin, using a human session |
| Restore a revision | Anyone who may edit the PRD |

All require current workspace membership. The server checks each write.
The [database policies](./database-and-rls.md#prd-history-writes)
allow the revision that accompanies an admin's commit, and those a restore
writes.

## Where it lives

- **Database** (`server/db/migrations/20261228100000_page_access.sql`): `restricted` on
  `projects`, `prds`, `roadmap_nodes`; `page_grants` (page, person, level, `below`); and
  `_project_level`, `_prd_level`, `_node_level`, `_page_level`. Every read policy asks
  these, so search, export, the coach, the CLI and agents follow without a check of their
  own. The level functions take the row's columns, not only its id: a `STABLE` function
  does not see the row the statement is writing, and `RETURNING` is judged by the read
  policy.
- **Store**: `requirePage`, `requireNodeWriter`, `requireWriterUnder`, `requireNodeManager`,
  `requireNodeSharer` (`server/internal/store/authz.go`); sharing in `page_access.go`. A page
  someone cannot open answers "not found".
- **API** (`server/internal/api/page_access.go`), for a manager of the page and never an
  agent token:

| Route, under `/projects/{id}`, `/prds/{id}` or `/roadmap/{id}` | Effect |
| --- | --- |
| `GET …/access` | `{restricted, open, people}`: each person's level, the reason, the page it comes from, and the grant on this page if there is one |
| `PATCH …/access` `{restricted}` | Stop following the parent, or follow it again |
| `PUT …/access/{userId}` `{level, below}` | Share, or change a share |
| `DELETE …/access/{userId}` | Take the share back |

- **Pages**: one dialog for the three kinds (`client/lib/features/access/`). The client shows
  a control by `access`; the server decides again on every write.

- **A page that is open** when access ends, or the page is deleted, shows the closed page
  within half a minute, or when its tab gets the focus back. The roadmap learns it from its
  live stream. The project and PRD pages read themselves again every 30 seconds, never in a
  hidden tab (`client/lib/features/access/still_open.dart`): a stream in each tab would use
  up the browser's few connections. PRD text that was not saved stays on the closed page, to
  be copied (`client/lib/features/prd/prd_closed.dart`).

Project, PRD and task views carry `access` (`none`, `view`, `edit`, `manage`) and
`restricted`.

## What follows from it

- **Restricting** first names on the page everyone the parent let in by name, so only
  "everyone in the workspace" falls away.
- **Choosing who is in charge, or a new parent,** changes who can open a task. On a page
  everyone sees, edit is enough; on a restricted one it takes manage.
- **Handing back or leaving a restricted task** leaves the person a view of it. Leaving the
  workspace takes all their shares along.
- **A restricted PRD builds a restricted project** for the same people.
- **A project someone may not open** but holds a task or PRD in appears by name, with
  `access: none` and nothing else.
- **Moving a PRD** (`POST /prds/{id}/move {projectId}`, null for none) takes its author or a
  workspace admin, and edit on the project it goes to that reaches the pages below. It never
  opens what was hidden: a PRD that a restricted project kept from the workspace becomes
  restricted itself, for the people who could open it by name. A PRD everyone could open
  follows its new project. A task keeps its link to the PRD in whichever project the task is:
  a task may come from any PRD of the workspace, and who may not open the PRD sees no link.
- **Deleting a PRD** (`DELETE /prds/{id}`) takes its author or a workspace admin. Its chats,
  revisions and commits go; tasks stay without the link; the idea it came from can be
  converted again. `GET /prds/{id}/contents` counts all of it, hidden tasks and other
  people's chats too, for the question before.
- **Hidden tasks** still count in totals and still block. A blocker appears without its
  title, with who is in charge and its date (`restrictedWaits`). A branch that holds one
  cannot be deleted by someone who cannot see it (409 `restricted_tasks`). A task's path
  names the tasks above it even when they are hidden, so people can tell where it sits.
- **The feed** shows a line about a task to those who see the task. A line about a deleted
  task needs edit on the project, since what it was is no longer known.
- **Ideas** are the author's alone, workspace owner included.

## Workspace owner

`workspaces.creator_id` is the owner, always an admin. Nobody can demote or remove them, and
they cannot leave (409 `workspace_owner`) before `POST /workspaces/{id}/transfer {userId}`.
Only they can delete the workspace.

The workspace code lets anyone who has it join. Only managers get it: `code` is `""` in every
answer to anyone else, and the web names the managers to ask. It is replaced whenever a membership
ends (removed, left, account deleted), in the same transaction, by the trigger on
`workspace_memberships`, which also [tells](./alerts.md#somebodys-place-in-a-workspace) whoever was removed. A manager replaces it with
`POST /workspaces/{id}/code` (a person only, never an agent), which the web calls "New code".
`GET /workspaces/{id}/members` carries `taskCount`, the tasks each member owns, for the question
before a removal: everyone's to a manager, else only one's own
(`insideout._member_task_counts`).

## Checks

`server/internal/store/page_access_test.go` (the rule, on PostgreSQL),
`server/internal/api/page_access_routes_test.go` (every read, for a page someone may not
open). A plain member lists a 656-task project in about 42 ms on a laptop, a manager in 13.
