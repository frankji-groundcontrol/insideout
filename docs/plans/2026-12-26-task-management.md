# 2026-12-26 — Task management: My Work, permissions, deadlines, alerts

**Status:** step 1 built and verified on a branch
([changelog](../changelogs/2026-12-26-my-work-page.md)); steps 2 to 5 not started. The owner approved the design on 2026-12-26.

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
