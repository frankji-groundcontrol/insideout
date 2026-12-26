# 2026-12-26 — Task management: My Work, permissions, deadlines, alerts

**Status:** step 1 merged (#62,
[changelog](../changelogs/2026-12-26-my-work-page.md)); step 2 built
([rule](../changelogs/2026-12-26-page-access.md), [pages](../changelogs/2026-12-26-page-access-pages.md)); step 3 next. The owner approved the design on 2026-12-26.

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

### How step 3 is built

**One rule for late.** A due date is a calendar day. A task is late once that day is over in
the workspace's time zone, which its managers set. Every surface reads the server's answer:
late, due today or tomorrow, due within seven days, later.

**Two sides agree on a date.** One is the person in charge of the task; the other is
whoever can change what the task hangs from.

| Situation | What each side can do |
| --- | --- |
| No date, or only your own date so far | Set or change it freely |
| The other side gave the date | The person in charge agrees, or suggests another with a reason |
| Agreed | From above: move it with a reason, and it has to be agreed again. In charge: suggest another with a reason |
| Another date is suggested | From above: accept it, which agrees it, or keep the old one |

- The date in force stays in force while a suggestion waits, so suggesting never hides that
  a task is late. The first agreed date is kept and shown after every move.
- An answer names the date it answers, so nobody agrees to one that just changed.
- Agreeing and accepting are a person's word: an agent may set and suggest dates, no more.
- A new person in charge has not agreed to anything yet. Dates from before this step carry
  no agreement and ask for none.

**One page**, across workspaces: everything unfinished the reader answers for (level Manage),
by date, person or project, with what waits for their answer first. API `GET /deadlines`, CLI
`deadlines`, MCP `deadlines`.

It ships in two parts: the rules with API, CLI and MCP, then the pages.

## Step 4 — Urgent alerts and the bell

- Shown at every login and reopening, until each is marked as read. Read is not done.
- Anyone who can see a task may send its owner an urgent request with a reason: one
  open request per task and sender, five a day. It can be withdrawn; finishing the
  task closes it.
- Overdue tasks share one alert, back the next day while any is late.
- Everything else goes to a quiet bell.

## Step 5 — PRD to tasks

- A task links to its PRD section and says what done means.
- The tree shows it (owner, 2026-12-26: "allow PRD information linked with nodes on
  tree"): a linked task carries a PRD mark; its details show the section's text as
  committed, whether it changed since, and open the PRD at that section. The PRD lists
  the tasks linked to each section. Someone who may not open the PRD sees neither.
- A new commit suggests tasks to add, change or remove; a person accepts each.

## Step 6 — The coach as project manager

Asked for by the owner on 2026-12-26: "the coach will serve as PM during roadmap and
trees", and "api cli mcp skills should be designed in roadmap and trees". **Approved
on 2026-12-26.** It takes the place of slice 3 of the
[browser coach](./2026-12-24-coach-browser-agent.md).

**Four jobs**, on the roadmap, an opened tree and My Work, in the same bubble:

| Job | What the person gets |
| --- | --- |
| Plan | Tasks drafted from the committed PRD, each linked to its section |
| Break down | A task split into sub-tasks, with "done when", order and dates |
| Check | What is late, undated, in nobody's charge, blocked, or behind a changed PRD |
| Report | Where the work stands, for a manager, each line linked to its task |

- **The server finds, the coach explains.** The Check list is plain rules over stored facts,
  the same with or without a model, so nothing in it can be invented.
- **One change list.** The coach never edits a tree. It hands in a list of changes (add, edit,
  move, split, link, date, person in charge), each with its reason and its source: a PRD
  section, a task, or what the person said. The person ticks what to accept. The accepted
  ones are saved together under that person's rights, recorded, and can be undone.
- **Refused by the server, not by the prompt:** a change without a source, one on a task
  that changed meanwhile, one the person could not make themselves.
- **It works only while the page is open.** Alerts (step 4) reach people who are away.

**One design for every way in.** Each action is an API route first; the rest call it.

| Action | API | CLI | MCP |
| --- | --- | --- | --- |
| Check a project or a branch | `GET /projects/{id}/check` | `roadmap check` | `roadmap_check` |
| Hand in a change list | `POST /projects/{id}/changes` | `roadmap propose` | `roadmap_propose` |
| Read change lists | `GET /projects/{id}/changes` | `roadmap changes` | `roadmap_changes` |
| Accept, reject, undo | `POST /changes/{id}/decision`, `/undo` | person only | none |
| Link a task to a PRD section | `PATCH /roadmap/{id}` | `roadmap update` | `roadmap_update` |

The skill (`SKILL.md`) gains one part, "Working as project manager": check, read the PRD
section, hand in a change list, report. The web coach's own instructions say the same.

A person's own agent still changes tasks directly, as today: it acts with that person's
rights (owner, 2026-12-26). The change list is the web coach's only way to write.

## Owner decisions, 2026-12-26

- Order from here: PRD links, deadlines, the coach as project manager, alerts last.
- Ideas stay private from the workspace owner until they are shared.
- Managers see restricted projects too.
- A new project can be viewed by the whole workspace until its owner restricts it.
  Projects that exist stay as they are.
- This replaces decision 2 of 2026-11-21 ("a default view, not a wall") from step 2 on.

Left out for now: phone notifications (email came with [the hardening](../changelogs/2026-12-26-harden-limits.md)), time tracking, performance scores.

## Checklist

- [x] Step 1: page, tests, real browser check, docs
- [x] Step 2: rule and API, then the pages
- [x] Step 5, first part: tasks linked to PRD sections, on every surface
- [x] Step 3: the rules, then the pages
- [x] Step 6, the check on every surface
- [x] Step 6, the change lists on API, CLI and MCP
- [x] Step 6, the coach on the roadmap, with the task changes a new commit suggests (step 5's last part)
- [x] Smaller limits: time zone choice, PRD link of drafted steps, Deadlines details, hidden tasks that wait on yours
- [x] Step 4
