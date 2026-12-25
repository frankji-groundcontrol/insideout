# 2026-12-26 — Task management: My Work, permissions, deadlines, alerts

**Status:** step 1 merged (#62,
[changelog](../changelogs/2026-12-26-my-work-page.md)); step 2's
server half built ([changelog](../changelogs/2026-12-26-page-access.md)), its pages next. The owner approved the design on 2026-12-26.

**Goal:** each person works from one tree of their own tasks. Managers see
whether agreed dates are met. Urgent requests cannot be missed. A page's owner
decides who sees it.

Each step is its own pull request.

## Step 1 — My Work

A page at `/my-work` with every task the person is in charge of, across projects.

- Three angles: **Tree** (the arrow unfolds in place, any depth), **By date**
  and **Waiting on others**.
- A title opens the task's details beside the tree, or full screen on a phone.
  The open task is in the address (`?task=`), so a link or the browser's Back works.
- **Focus** opens the task as its own full tree, with its path at the top.
- The details carry the same menu as the roadmap: edit, add a sub-task, delegate.
- No server change: `GET /roadmap/mine` gives the roots, and one roadmap read per
  project gives the tasks below them and the titles they wait on.
- By date and Waiting on others leave out tasks handed to someone else. The tree
  shows them, with the name.
- A task is late once its due day has ended.

## Step 2 — Permissions, after Lark

- Workspace roles: owner (new, one person, can be handed over), manager (today's
  admin), member. Owner and managers see and manage every project.
- A project, its PRD and each task are pages. Rights on a page: view, edit, manage.
- A page follows its parent. A person is added to "this page and below" or "this
  page only". Restricting a page stops it following its parent; the page says so
  and can follow again.
- Whoever is in charge of a task always sees it and everything below it. Above it
  they see only the titles of the path.
- A hidden task still counts in totals. Where it blocks someone it reads
  "Restricted task" with its owner, its due date and "Ask for access".
- The coach, search, exports, CLI and agents follow the person's rights.

### How step 2 is built

Two pull requests: the rule and its API, then the pages. Until the second lands nobody
can restrict anything, so the first changes nothing a person sees, except ideas (below).

- **One rule, in the database.** `_project_level`, `_prd_level` and `_node_level` give a
  person's level on a page: 0 none, 1 view, 2 edit, 3 manage. Every read policy asks them,
  so the API, the coach, search, export, CLI and agents follow without a check of their own.
- **Data:** `restricted` on projects, PRDs and tasks (the page does not follow its parent),
  and `page_grants` (page, person, level, this page only or below too).
- **Always 3:** workspace owner and managers, the project's owner, a PRD's author, whoever
  is in charge of the task or one above it. Otherwise the highest grant that reaches the
  page; with nothing restricted on the way up, at least 1 for every member.
- **Edit** on a project covers its details and tasks. Replacing the plan, the repo link,
  validation and proposal decisions stay with the project's owner and managers, as today.
- **Restricting copies** the people who had access by name, so only "everyone in the
  workspace" falls away and nobody shuts themselves out.
- **Handing a task back** leaves the person a view of it if they would lose sight of it.
- **A project you may not open** still shows its name when you hold a task or PRD in it,
  and nothing else of it.
- **Hidden tasks** count in totals and still block. Deleting or replacing a branch that
  holds one is refused for someone who cannot see it.
- **The feed** shows a line about a task only to those who see the task. A line about a
  deleted task needs Edit on the project.
- **Workspace owner** is `workspaces.creator_id`, made transferable; they cannot be demoted
  or removed, and hand over before leaving.
- **Ideas:** until now a workspace admin could open or drop another person's idea by its
  address. That ends: only the author can.
- **"Ask for access"** moves to step 4: a request nobody is told about helps no one.

## Step 3 — Deadlines

- One page, by person, project or date: overdue, next 48 hours, next 7 days, no date.
- Owner and managers see all; a project owner their project; anyone in charge of a
  task the work below it.
- A given date is agreed to, or another is suggested. Moving an agreed date needs a
  reason, and the first date stays visible.
- Late is decided in one time zone per workspace, on the server.

## Step 4 — Urgent alerts and the bell

- Shown at every login and reopening, until each is marked as read. Read is not done.
- Anyone who can see a task may send its owner an urgent request with a reason: one
  open request per task and sender, five a day. It can be withdrawn; finishing the
  task closes it.
- Overdue tasks share one alert, back the next day while any is late.
- Everything else goes to a quiet bell.

## Step 5 — PRD to tasks

- A task links to its PRD section and says what done means.
- A new commit suggests tasks to add, change or remove; a person accepts each.
- The coach suggests splits and next steps; a person confirms.

## Owner decisions, 2026-12-26

- Ideas stay private from the workspace owner until they are shared.
- Managers see restricted projects too.
- A new project can be viewed by the whole workspace until its owner restricts it.
  Projects that exist stay as they are.
- This replaces decision 2 of 2026-11-21 ("a default view, not a wall") from step 2 on.

Left out for now: email and phone notifications, time tracking, performance scores.

## Checklist

- [x] Step 1: page, tests, real browser check, docs
- [ ] Step 2
- [ ] Step 3
- [ ] Step 4
- [ ] Step 5
