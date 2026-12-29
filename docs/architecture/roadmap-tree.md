# Roadmap tree

The roadmap is one tree of nodes per project. This page describes how the tree
is stored, who may write it, and how it is read today, then the target that
gives each person their own work tree. The product rule is in
[PRODUCT.md](../../PRODUCT.md) under "Personal work trees and delegation". The
design source is
[41-task-tree-target-design.md](../review/2026-11-21-focused-review-5/41-task-tree-target-design.md);
the owner's decisions are recorded in the
[review 5 open findings](../issues/2026-11-21-review-5-open-findings.md).

## Current state

### Data

`insideout.roadmap_nodes` is created in
`server/db/migrations/20260722120000_roadmap_nodes.sql:10-22` and widened by
later migrations:

| Column | Meaning | Added in |
| --- | --- | --- |
| `id`, `project_id` | Node and its project (`ON DELETE CASCADE`) | `20260722120000_roadmap_nodes.sql:11-12` |
| `parent_id` | Self reference; `NULL` marks a root; deleting a node cascades to its subtree | `20260722120000_roadmap_nodes.sql:13` |
| `title`, `description`, `position`, `meta` | Content and sibling order | `20260722120000_roadmap_nodes.sql:14-19` |
| `status` | `locked`, `pending`, `in_progress`, `done`, `validated` | `20261011140000_roadmap_validation.sql:17-19` |
| `created_by`, `updated_by` | Attribution, `ON DELETE SET NULL` | `20260726100000_roadmap_attribution.sql:9-11` |
| `deadline` | Explicit deadline | `20260822120000_roadmap_deadlines.sql:4` |
| `deadline_by`, `deadline_agreed_by`, `first_deadline`, `deadline_suggested`, `deadline_suggested_by`, `deadline_note` | Where the two sides of the date stand (see Deadlines below) | `20261230100000_deadline_agreements.sql` |
| `acceptance` | The sentence that says what done means | `20261005120000_roadmap_acceptance_owner.sql:7` |
| `owner_user_id` | The one human owner, nullable, `ON DELETE SET NULL` | `20261005120000_roadmap_acceptance_owner.sql:8` |
| `validation_reason`, `validated_by`, `validated_at` | The human validation milestone | `20261011140000_roadmap_validation.sql:24-29` |
| `completion_reason` | The person's reason for done without evidence, in any words | `20261020150000_roadmap_completion_reason.sql:6-7` |

The store selects every column except `meta`
(`server/internal/store/roadmap.go`). Evidence rows hang off a node in
`insideout.roadmap_evidence` (`20260821130000_roadmap_evidence.sql`). A synced
commit keeps its own date in `committed_at`, there and on its `project_updates`
row (`20270106140000_commit_dates.sql`); null on other rows and older ones. Every
change of `owner_user_id` appends a row to the append-only
`insideout.roadmap_node_assignments` (node, from, to, assigned by, kind
`delegate`, `handback` or `cleared`, note, time), and `project_updates` carries
a nullable `node_id` with the kinds `node_delegated`, `node_handed_back` and
`node_done` (`20261121110000_roadmap_node_assignments.sql`), and `node_deadline`
(`20261230100000_deadline_agreements.sql`).

### The owner column

`owner_user_id` is the one human responsible for a node, and owning a node is
write authority over it and everything below it (next section). It is set
through `ownerId` on `PATCH /api/v1/roadmap/{nid}`
(`server/internal/api/roadmap.go`); the store refuses an owner who is not a
member of the node's workspace, and an agent token is refused on any `ownerId`
(owner decision 4). `POST /api/v1/roadmap/{nid}/delegate {toUserId, note}` sets
the owner too, and `POST /api/v1/roadmap/{nid}/handback {note}` lets the current
owner return the node to whoever made its latest `delegate` row (nobody when
that is unknown, themself, or no longer a member); both are human-only
(`server/internal/api/roadmap_delegation.go`,
`server/internal/store/roadmap_assignments.go`). Every owner change, through
either route or `PATCH`, appends an assignment row and a `node_delegated` or
`node_handed_back` feed row naming the node; a `PATCH` that re-sends the shown
owner is no change. The feed text names the node, not the people: who-to-whom is
read from `GET /roadmap/{nid}/assignments`, newest first with names resolved at
read time. A node reaching done writes a `node_done` feed row. Moving an
ownerless leaf to `in_progress` makes the acting human its owner (the feed row
keeps the kind `node_delegated` but reads "Took on", since the actor assigned
it to themself), and a build
seeds its first in-progress leaf owned by the builder (one `delegate`
assignment row by the builder, no feed row), so work in progress has
one owner (`claimStartedLeaf`, `server/internal/store/roadmap_completion.go`).
A member who leaves or is removed from a workspace stops owning its nodes in the
same transaction, each recorded as a `cleared` row and a `node_handed_back`
feed row by the remover (`RemoveMember`, `server/internal/store/memberships.go`);
an account erasure records `cleared` rows too (`server/internal/store/erasure.go`).
A node's children stay ownerless; ownership is inherited as authority, not
copied. The web hands a node on through the node menu's "Delegate to…" and
"Hand back" items, and the Edit form's owner picker shows only to a caller who
may change that node's owner
(`client/lib/features/project/roadmap_node_delegate.dart`,
`roadmap_node_edit.dart`); the CLI delegates with `roadmap delegate`/`handback` and `update --owner`; the
MCP has no delegation tool, since every MCP tool acts through an agent-scope
token (see the MCP paragraph below).

### One write rule

A write to a node takes Edit on it, by the rule of [page access](./page-access.md):
the project owner, a workspace admin, whoever is in charge of the node or one above
it, or someone it is shared with. `insideout._can_write_node(node, user)` answers it,
to the store (`requireNodeWriter`) and to the row-level security policies alike. The
store's predicates live in `server/internal/store/authz.go`:

| Write | Rule |
| --- | --- |
| Edit a node (title, description, status, deadline, acceptance, completion reason) | `requireNodeWriter` on the node |
| Change a node's owner (`PATCH ownerId`, delegate) | `requireNodeManager`: Edit on the node and on what it hangs from; `requireNodeSharer`: Manage, when the node is not open to the whole workspace |
| Hand a node back | its current owner only |
| Create a node | `requireWriterUnder`: Edit on the parent (a root: the project) that reaches below |
| Move a node | `requireNodeManager`; for a new parent also `requireNodeSharer` on the node and `requireWriterUnder` there |
| Delete a node and its subtree | `requireNodeManager`; a subtree with evidence or done or validated nodes only with `?force=true`, which leaves a note in the feed; never when it holds a task the actor cannot see |
| Break a node down (expand and its confirm) | `requireNodeWriter` on the node; the draft route refuses before the planner runs. The steps take over the node's PRD link |
| Add a validation observation | `requireNodeWriter` on the node |
| Validate a node | `requirePlanWriter` |
| Replace the whole tree (Build) | `requirePlanWriter`; before a project is linked, the PRD's author or a workspace admin. The draft route refuses the others before the planner runs |
| File an agent proposal about no node | `requirePlanWriter` (project-level writes) |
| File an agent proposal about a node (`nodeId`) | `requireNodeWriter` on that node, which must be in the project (owner decision 7); a root-scoped agent token must name a node inside its root |
| Decide a proposal, apply proposal items | `requirePlanWriter` |

`requireNodeManager` is what keeps a delegate inside the subtree they were
handed: they may edit their root R and everything under it, add and break
down anywhere in it, and move, delete or re-delegate nodes strictly below R,
but never move, delete or reassign R itself, validate, or replace the tree.
Plan writers keep every right. Pinned on PostgreSQL by
`server/internal/store/roadmap_delegate_test.go`.

### Row-level security

`roadmap_nodes_update` and `roadmap_nodes_delete` call
`_can_write_node(id, current_user_id())`; `roadmap_nodes_insert` pins
`created_by` to the caller and calls `_can_write_under` on the parent; `evidence_owner_insert` on `roadmap_evidence`
calls it on the node. A child's `project_id` must equal its parent's
(`_node_project`), on insert and on update, so a writable parent never links
a row into another project, and an update may not change `project_id`. `roadmap_nodes_select` shows the nodes the caller may view. The functions are
`SECURITY DEFINER`, owned by `insideout_owner`, so a policy on
`roadmap_nodes` never queries the table it guards (BUG-007).

What the database holds is narrower than the store's rule: a row can be
updated or deleted only when its current position is writable, and an insert
needs a writable parent in the same project. The policies judge the tree as
it stood when the statement started, so they do not check where an updated
row lands inside the project (a raw reparent under a sibling branch), the
rules for R itself (move, delete, reassign), or validation. Those are
enforced only in the store (`requireNodeManager`, `requirePlanWriter`).

### Routes

| Route | Effect | Code |
| --- | --- | --- |
| `GET /api/v1/projects/{pid}/roadmap` | Whole tree as a flat list, the nodes the caller may view (one can name a parent that is not in the list); `?root={nid}` restricts it to that node and its descendants, root first (404 for a node outside the project); with no `?root`, a root-scoped agent token reads its root's subtree when the root is a node of the project | `server/internal/api/roadmap_read.go`, `server/internal/store/roadmap_read.go` |
| `GET /api/v1/projects/{pid}/roadmap/steps` | One level in dependency order (see Steps below); `?root={nid}` opens that node | `server/internal/api/roadmap_steps.go`, `server/internal/roadmaptime/steps.go` |
| `GET /api/v1/roadmap/{nid}` | One node: `{node, ancestors: [{id, title, ownerId}] root first, projectId, projectName}` (`ownerId` is a user id or null, so a client sees that the caller owns the opened tree through an ancestor; `mine` ancestors carry it too); 404 when not visible | `server/internal/api/roadmap_read.go` |
| `POST /api/v1/projects/{pid}/roadmap` | Create a node | `server/internal/api/roadmap.go` |
| `PATCH /api/v1/roadmap/{nid}` | Edit fields, status and owner. `base: {title, description, acceptance}`, optional, says what a written text was based on: when somebody else changed that text since, nothing is written (409 `node_changed`). The web sends it for each text it writes; the CLI and MCP do not | `server/internal/api/roadmap.go` |
| `POST /api/v1/roadmap/{nid}/move` | Re-parent or reorder; a `position` past the last sibling is the place right after it | `server/internal/api/roadmap_move.go` |
| `GET /api/v1/roadmap/{nid}/branch` | What that delete would take: `{liveCount, evidenceCount, doneCount, validatedCount}`, to whoever may delete the node; human-only | `server/internal/api/roadmap_delete.go` |
| `DELETE /api/v1/roadmap/{nid}` | Delete with subtree; 409 `roadmap_delete_has_history` with the counts unless `?force=true` (the CLI: `roadmap delete --force`) | `server/internal/api/roadmap_delete.go`, `server/internal/store/roadmap_delete.go` |
| `POST /api/v1/roadmap/{nid}/delegate`, `/handback` | Hand a node to a member (400 for a non-member), hand it back | `server/internal/api/roadmap_delegation.go` |
| `GET /api/v1/roadmap/{nid}/assignments` | The node's owner history, newest first | `server/internal/api/roadmap_delegation.go` |
| `POST /api/v1/roadmap/{nid}/dependencies`, `DELETE .../dependencies/{did}` | Make a node wait on another, or stop it (see Dependencies below) | `server/internal/api/roadmap_dependencies.go` |
| `GET /api/v1/roadmap/{nid}/prd` | The PRD text behind a node (see PRD links below); 404 with no link, or when the caller cannot open the PRD | `server/internal/api/roadmap_prd_link.go` |
| `GET /api/v1/prds/{id}/tasks` | The nodes linked to a PRD that the caller can open: `{id, projectId, projectName, title, status, section, ownerName?, deadline?, changed}` | `server/internal/api/roadmap_prd_link.go` |
| `POST /api/v1/roadmap/{nid}/deadline` | One side's answer on a date: `{action: agree\|suggest\|accept\|decline, date, note}` (see Deadlines below); an agent token may only suggest | `server/internal/api/roadmap_deadline.go`, `server/internal/store/roadmap_deadline.go` |
| `GET /api/v1/deadlines` | The unfinished tasks the caller manages, over every workspace of theirs; `?workspace=`, `?project=`, `?person={id\|me}`, `?due=late\|soon\|week\|later\|none` | `server/internal/api/roadmap_deadline.go`, `server/internal/store/roadmap_deadline_list.go` |
| `GET /api/v1/workspaces/{id}/roadmap/mine` | The topmost nodes the caller is in charge of in the workspace, each `{node, projectId, workspaceId, projectName, ancestors, now, waitsOn, blocking}`, by project then position (see People in charge below) | `server/internal/api/roadmap_mine.go`, `server/internal/store/roadmap_mine.go`, `roadmap_first_glance.go` |
| `GET /api/v1/roadmap/mine` | The same across every workspace the caller is a member of | `server/internal/api/roadmap_mine.go` |
| `GET /api/v1/roadmap/{nid}/glance` | One node as its person in charge sees it: `{node, inCharge, now, waitsOn, blocking}` (see People in charge below); 404 when not visible, 400 for a bad id; agent tokens may call it | `server/internal/api/roadmap_glance.go`, `server/internal/store/roadmap_glance.go` |
| `GET /api/v1/projects/{pid}/roadmap/progress` and `/stream` | Progress view and its live ping; `?root={nid}` restricts it to one subtree, and a root-scoped agent token defaults to its root as the list does (`requestRoot`, `server/internal/api/roadmap_steps.go`); Next ranks ready items first (see People in charge below) | `server/internal/api/roadmap_progress.go` |
| `GET /api/v1/projects/{pid}/check` | What needs attention in the plan, `{unfinished, findings}`; `?root=` as for Progress (see Check below) | `server/internal/api/roadmap_check.go` |
| `GET`, `POST /api/v1/projects/{pid}/changes` | The caller's change lists, newest first; hand one in `{summary, changes}` (see Change lists below) | `server/internal/api/roadmap_changes.go`, `server/internal/store/roadmap_changes.go` |
| `POST /api/v1/changes/{id}/decision` and `/undo` | Make the ticked changes `{accept: [0, 2]}`, or take them back; human-only | `server/internal/api/roadmap_changes.go` |
| `GET`, `POST /api/v1/roadmap/{nid}/evidence` | Read evidence, add an observation | `server/internal/api/roadmap_validation.go` |
| `POST /api/v1/roadmap/{nid}/validate` | Human validation | `server/internal/api/roadmap_validation.go` |
| `GET /api/v1/bookmarks`, `PUT`/`PATCH`/`DELETE /api/v1/roadmap/{nid}/bookmark` | Personal node shortcuts with `notifyMode` (`none\|node\|subtree`), cycle-safe health hydration (`late`, `waitsOn`, `blocking`, `unreadCount`), urgency ordering; `PATCH` updates existing rows only (human-only; never grants access) | `server/internal/api/roadmap_bookmarks.go`, `server/internal/store/roadmap_bookmarks.go`, `roadmap_bookmarks_health.go` |
| `POST /api/v1/prds/{pid}/build` and `/confirm` | Draft (read-only, approved PRD only; drafted in the language of the PRD's text, Chinese or English; for a PRD without text in `?locale=`, else that of the caller's coach chats) and replace the tree; confirm creates the project and refuses to erase evidence or done or validated nodes without `force` | `server/internal/api/roadmap_ai.go` |
| `POST /api/v1/roadmap/{nid}/expand` and `/confirm` | Break a node down; `locale` in the draft request sets its language, else the PRD chat's, else the task's own text | `server/internal/api/roadmap_expand.go` |
| `GET /api/v1/agent/context` | Agent briefing; with no focus it opens on what the caller is in charge of (see Agent context focus below) | `server/internal/api/agent_routes.go`, `server/internal/api/agent_context_charge.go` |

Every node view carries `dependsOn` (see Dependencies below), `canWrite`, the
caller's right under `_can_write_node`, and `rollup {leaves, done, validated, earliestDeadline}`
over the leaves at or below it (a leaf counts itself; `done` counts done and
validated, the Progress rule; `earliestDeadline` is the earliest deadline among
the unfinished leaves). Every read adds one query for the nodes below, hidden ones included
(`roadmaptime.Rollups`)
(`server/internal/store/roadmap_views.go`), so a write that leaves the caller
without authority (handing back their own node) answers `canWrite: false`.
Project views carry `canWritePlan`, the caller's plan-writer right. An agent
token may read one node, the subtree list, `mine` and the owner history, and
may edit through `PATCH`, but is refused on `ownerId`, delegate and hand-back
(`server/internal/api/agent_scope.go`); delete is human-only. An agent token
minted with a `rootNodeId` writes only inside that subtree
([agent token scope](./agent-token-scope.md)). The only change signal is an in-memory callback
(`server/internal/store/pool.go`) that pings open progress streams. The web
has one roadmap route per project (`client/lib/router.dart`). MCP exposes
`roadmap_add`, `roadmap_move` and `roadmap_evidence` (no `roadmap_delete`: delete is human-only)
(`server/internal/mcpserver/tools_roadmap.go`), and the tree tools
`roadmap_list` and `progress` (both take `root`), `roadmap_node`,
`roadmap_mine`, `roadmap_update` (with `acceptance`; no owner or completion reason, which an agent token is refused) and
`roadmap_assignments` (`server/internal/mcpserver/tools_roadmap_tree.go`); it
has no delegate or hand-back tool, since every MCP tool acts
through an agent-scope token and those routes are human-only. `workspace_members` lists who can be put in
charge; an agent gets that list without e-mail addresses (`server/internal/api/members.go`). The CLI has the
tree verbs and those three (`roadmap show`, `mine`, `delegate`,
`handback`, `assignments`, `--root`, `update --owner/--acceptance`, and
`members`; `server/cmd/insideout/cli_roadmap_tree.go`) over the Go client
(`server/internal/apiclient/roadmap.go`, `roadmap_tree.go`).

### Dependencies

A node may wait on other nodes of its project, across branches, so parallel
work can merge. `insideout.roadmap_dependencies (node_id, depends_on_id,
created_by, created_at)` holds one row per link: `node_id` waits on
`depends_on_id`. The pair is the primary key, both ids reference
`roadmap_nodes` with `ON DELETE CASCADE` (deleting either node, or replacing
the whole tree, drops the link), and a check refuses a node waiting on itself
(`server/db/migrations/20261122100000_roadmap_dependencies.sql`). RLS follows
the waiting node: whoever sees it reads its links; an insert
needs `created_by` to be the caller, `_can_write_node` on `node_id`, and both
ends in one project; a delete needs `_can_write_node` on `node_id`.

The store (`server/internal/store/roadmap_dependencies.go`) adds and removes a
link behind the per-project advisory lock and pings the progress streams. It
refuses a link between a node and its own ancestor or descendant (the tree
already says that, `ErrDependencyInTree`) and one that closes a cycle of
waiting (`ErrDependencyCycle`), also through sub-tasks: a node is finished only
once those below it are, so waiting on the parent of a node that waits on you is
a cycle (`20270105130000_dependency_through_subtasks.sql`); re-adding an existing link is no change. The
writer of the waiting node decides; any node of the project the caller can see
may be waited on.

| Route | Answer |
| --- | --- |
| `POST /api/v1/roadmap/{nid}/dependencies {"dependsOnId"}` | 201 with the node view of `{nid}` |
| `DELETE /api/v1/roadmap/{nid}/dependencies/{did}` | 204, or 404 `dependency not found` when there is no such link |

Errors: 400 for a bad id or `dependency_self`; 403 for a caller who does not
write `{nid}`; 404 for a node not visible or in another project; 409
`dependency_in_tree` or `dependency_cycle`
(`server/internal/api/roadmap_dependencies.go`). Agent tokens may call both
routes; a root-scoped token needs `{nid}` inside its root (the waited-on node
may lie anywhere in the project). Every node view carries `dependsOn`, the
waited-on ids, oldest link first, `[]` when none. The agent context lists a
node's unfinished dependencies (not done or validated) as `waitsOn` titles on
each leaf, and on the focus what its whole subtree waits on (see Agent
context focus below). The Go client has `AddRoadmapDependency` and
`RemoveRoadmapDependency`, the CLI `roadmap depend --on <node> <node>` and
`roadmap undepend --on <node> <node>`, MCP `roadmap_dependency_add` and
`roadmap_dependency_remove`.

Known limit: a move is not checked against existing links, so moving a node
under the node it waits on (or the reverse) keeps a link the add would now
refuse as `dependency_in_tree`.

### PRD links

A node can name the PRD section it comes from (`prd_id`, `prd_section`,
`prd_revision`, migration `20261229100000_task_prd_link.sql`,
`server/internal/store/roadmap_prd_link.go`). One link per node.

- **Set** by `PATCH /roadmap/{nid}` with `prdSection` (a section key; `""` unlinks) and
  `prdId`, which defaults to the linked PRD, else the one the project was built from. It
  needs write on the node and view on a PRD of the same workspace, else 400 `prd_link`.
  Building a roadmap from a PRD links each drafted node that carries a `section`.
- **Changed**: the section's text in the PRD's latest commit differs from its text in the
  commit the node was linked at (`prd_revision`; the first commit, for a node linked before
  any). Working edits never count. Sending the same section again marks the new text as
  checked.
- **Who sees it**: every read joins `prds` under the caller's own rights, so node views carry
  `prd {prdId, title, section, changed}` only for someone who can open the PRD. The text is
  never copied onto the node; `GET /roadmap/{nid}/prd` answers it with `before` when it changed.
- **On the web**: a mark on every card, box and My Work row; the text in the node's details
  and behind a button on an opened node; the linked tasks under each section of the PRD page,
  which opens at a section with `/prd/{id}?section={key}`.

The Go client has `RoadmapPrd` and `PrdTasks`, the CLI `roadmap prd <node-id>`,
`roadmap prd-tasks <prd-id>` and `roadmap update --prd-section KEY|clear [--prd <prd-id>]`,
MCP `roadmap_prd`, `prd_tasks` and `roadmap_update(prd_section, prd_id)`.

### Deadlines

A due date is a calendar day, stored as an instant whose UTC date is that day. An RFC3339
date with an offset means the day it was written with. A task is **late once that day is over
in its workspace's time zone** (`workspaces.time_zone`, an IANA name, `UTC` until an admin
sets it). `server/internal/roadmaptime/day.go` counts the days; every node view carries them
as `daysLeft`, and `pressure` follows: overdue below 0, high risk today and tomorrow, near
within seven days.

Two sides agree on a date: the **person in charge** (the node's owner, else the nearest one
above it, else the project owner) and whoever has Edit on what the node hangs from
(**above**; `insideout._deadline_sides`). Someone who is both has nobody to ask.

| Where it stands | Who may do what |
| --- | --- |
| No date, or only your own so far | Set or change it freely |
| The other side gave it | In charge: agree, or suggest another. A `PATCH` is refused with 409 `deadline_suggest` |
| Agreed | Above: move it with `deadlineReason` (else 400 `deadline_reason`), and it has to be agreed again. In charge: suggest another |
| Another date suggested | Above: accept it, or decline. Whoever suggested it may take it back |

- The date in force stays in force while a suggestion waits.
- An answer names the day it answers; 409 `deadline_changed` when that is no longer the date.
- Accepting the date the person in charge suggested agrees it. Accepting anyone else's makes
  it a new date for them to agree to.
- `deadline_agreed_by` names the person in charge the agreement binds, so a new person in
  charge has agreed to nothing. `first_deadline` is the first agreed date, kept through every move.
- Agreeing, accepting and declining are a person's word: an agent token may set and suggest.
- Dates from before the migration have no `deadline_by`, so nobody is asked about them.
- Moving an agreed date and every answer write a `node_deadline` feed row.

A node view carries `agreement {byId, by, agreed, waits, maySet, first, suggested, suggestedById, suggestedBy,
note, answer}` once someone is on record for its date; `answer` is what waits for the caller:
`agree`, or `decide` on a suggested date. `waits`: the other side has yet to agree. `maySet`:
the caller moves the date with a `PATCH`; else they suggest. `GET /deadlines` lists what the caller has Manage on:
a branch when it has a date of its own, an undated task when nothing hangs below it.

The Go client has `Deadlines` and `AnswerDeadline`, the CLI `deadlines` and `roadmap deadline`,
MCP `deadlines`, `roadmap_deadline_suggest` and `roadmap_update(deadline, deadline_reason)`.
The time zone is set with `workspace update --time-zone` (MCP `workspace_update`), or on the web
from the browser's list of zones (`client/lib/features/workspace/time_zone_card.dart`): in the
settings, and on the workspace page while it is still `UTC` and the admin is elsewhere.

On the web, `client/lib/features/deadlines/`: the `/deadlines` page (`deadlines_page.dart`, its
grouping and filter in the address), the answers and the mark that asks for one
(`deadline_answer.dart`), and how close a day is (`due.dart`, from `daysLeft`, also for My Work).
A new workspace gets the browser's zone; `features/workspace/time_zone_card.dart` switches it.

### Check

`GET /projects/{pid}/check` finds what needs attention in what the caller can see, by rule
(`server/internal/api/roadmap_check.go`). A finding is `{kind, id, title, status, inCharge,
deadline, daysLeft}`; one task may have several. Finished tasks have none.

| Kind | Rule |
| --- | --- |
| `late` | Its due day is over; the latest first |
| `blocked` | In progress while something it waits on is unfinished; or it waits on something late, or due after it. `waitsOn` names them |
| `prd_changed` | The PRD text it comes from changed; `prdId`, `section` |
| `undated` | Nothing below it, and no date on it or above it |
| `no_owner` | Nothing below it, and no owner on it or above it, so it falls to the project owner |

A task under one the caller cannot see is never `undated` or `no_owner`: the answer may sit in
the hidden part. CLI `roadmap check [--root]`, MCP `roadmap_check`.

### Change lists

The coach never edits a plan. It hands in a **change list**; the person it is for ticks what
to accept, and the accepted changes land together under that person's rights. A list is one row
of `insideout.roadmap_change_lists`, which only its person can read, so it may name what they
alone can open (`server/internal/store/roadmap_changes.go`, `roadmap_changes_apply.go`).

| Action | What it does |
| --- | --- |
| `add` | A new task under `parentId` (none: the top), with any of the fields of an edit. `ref` names it for later changes of the list, so a list can add a branch |
| `edit` | `title`, `description`, `acceptance`, `deadline`, `ownerId`, `status` (`pending`, `in_progress`, `done`; for `done` the reason becomes the completion reason), `prdSection` (with `prdId`) |
| `move` | Puts `taskId` last under `parentId` |
| `wait`, `unwait` | `taskId` waits on `onId`, or no longer does |
| `remove` | Deletes a bare task: one with sub-tasks, evidence, a history or finished work is refused (`change_holds`) |

Each carries a `reason` and a `source`: `{kind: "prd", section, quote}` (`prdId` when it is not
the one the project was built from), `{kind: "task", taskId}` or `{kind: "said", quote}`.

- **Refused when handed in** (409 `changes_refused`, with every problem as `{change, code,
  error}`, places from 0). The server makes the whole list in a transaction, as the person, and
  rolls it back. What they could not do themselves fails there, as does a change that changes
  nothing (`change_nothing`). `change_source`: the source cannot be read, or the quote is not in
  that PRD section, as committed or as written now. A `said` quote is
  looked up when the list comes with the `conversationId` of a chat of its person: words they did
  not write there are refused, and the source is stored as `checked`. Without a chat it cannot be
  checked, and the web says "your agent quotes you".
- **Decided once**, all accepted changes or none of them. A place the list does not have answers
  400 `change_place` and leaves the list open. `change_stale`: a task was changed since
  the list was made. `change_ref`: the change needs an added task that was not accepted.
- **Undone** last change first, while no touched task has changed and no work has gathered on an
  added one (`change_stale`). An edit's undo brings back where the date stood, agreement included.
- An accepted reason is the reason an agreed date moves. Decisions and undos leave a note in
  the feed that counts the changes and names nothing.
- Undoing an added task deletes it, which takes Edit on what it hangs from.

The CLI has `roadmap propose`, `changes`, `decide` and `undo`; MCP has `roadmap_propose` and
`roadmap_changes`, and no tool to decide. A person's own agent may still change tasks directly.

### People in charge

Each person sees what they are in charge of at the first glance (owner,
2026-11-22: "people-in-charge mode").

- **In charge.** A person is in charge of the nodes they own and, for a
  project root nobody owns, the project owner and every workspace admin are
  (`insideout._is_plan_writer`). `mine` lists the topmost of these: a node
  under one the caller is already in charge of is not listed again. On the
  Spark demo Maya (project owner) and Jo (admin) both get "Spark MVP", Leo
  gets Matching and Chat, Sam his three branches and leaves
  (`server/internal/store/roadmap_mine.go`).
- **First glance.** Each `mine` root carries `workspaceId`, `now` (the
  in-progress dated nodes at or below it, as Progress picks its Now, earliest
  deadline first, each a Progress item with `pressure`, `ownerName` and
  `waitsOn`), `waitsOn` (unfinished nodes outside the root that unfinished
  work inside waits on) and `blocking` (unfinished nodes outside that wait on
  unfinished work inside), each `{id, title, status, ownerName}` by title,
  `[]` when none. One the caller may not open has no title and
  `restricted: true`, in both lists (`_waits_on`, `_waited_by`). Unfinished means not done or validated, on the node's own
  status. These sit on the `mine` wrapper; the node view is unchanged
  (`server/internal/store/roadmap_first_glance.go`,
  `server/internal/api/roadmap_mine.go`).
- **Across workspaces.** `GET /api/v1/roadmap/mine` answers the same for every
  workspace of the caller's; agent tokens may call it. The Go client's
  `RoadmapMine("")`, the CLI `roadmap mine` with no id and MCP `roadmap_mine`
  without `workspace_id` use it.
- **View as the person in charge.** `GET /api/v1/roadmap/{nid}/glance`
  answers any visible node with `inCharge {userId, name, via, projectOwner}`:
  the node's owner, else the nearest owned ancestor's owner with `via`
  `{id, title}` naming that ancestor, else the project owner with
  `projectOwner: true`, `null` only when none exists; `waitsOn` and
  `blocking` mean what they mean on a `mine` root, for the node's subtree. Its
  `now` also holds every other unfinished node there, itself included, that is
  late or due within a week (`roadmaptime.Glance`).
  On Spark, Profile builder answers Priya via Onboarding & profiles and Spark
  MVP answers Maya as project owner. The Go client's `RoadmapGlance`, the CLI
  `roadmap glance <node>` and MCP `roadmap_glance` read it
  (`server/internal/store/roadmap_glance.go`).
- **Narrow first.** Lists across workspaces (`mine`, `/deadlines`) take only nodes of
  `insideout._my_project_ids()`. The read policy cannot use an index: alone, it would weigh
  every task in the database.
- **Now order.** Now is sorted by deadline, so late work leads.
- **Next order.** Every Progress item carries `waitsOn`, the unfinished nodes
  it waits on as `{id, title}`, omitted when none. Next puts the ready items
  (nothing unfinished to wait on) before the waiting ones, each group by
  deadline, then keeps the first three, so a ready item due later outranks a
  waiting one due sooner (`server/internal/roadmaptime/roadmaptime.go`). The
  web Progress card shows the PRD mark (`prd` on the item) and "Waits on: <titles>"
  (`client/lib/features/project/roadmap_progress_view.dart`).
- **Feed.** `GET /api/v1/projects/{pid}/updates?node={nid}` keeps the updates
  about that node and the nodes below it. Only delegation, hand-back and done
  rows and proposals filed about a node carry `node_id`; notes, progress,
  blockers and the decision notes carry none, so they never match. A node of
  another project answers 404. `?pending=true` keeps the agent proposals
  with no decision yet, and only for a caller who may decide them (a plan
  writer); anyone else gets an empty page. Both combine with `before` and
  `limit` (`server/internal/store/project_updates.go`). Each row has
  `authorName`, and `toName` when it is about a handover. The server writes
  these sentences in English; `client/lib/features/project/project_update_text.dart`
  words them in the reader's language, so a changed sentence changes there too.

### Agent context focus

`GET /api/v1/agent/context?focus={nid}` answers 404 for a focus that is not a
node of the project. In implementation mode the `focus` block carries the
node's description and `path` (ancestor titles, root first), and `leaves`
lists only the leaves of the focus subtree (the focus itself when it is a
leaf) (`server/internal/agentcontext/agentcontext.go`). With no `focus`, a
root-scoped agent token is briefed on its root.

Otherwise, with no `focus`, implementation mode opens on what the caller's
human is in charge of in the project (owner decision, 2026-11-22: the nodes
they own, and an unowned root when they are a plan writer, that is the
project owner or a workspace admin; topmost only). One such node becomes the
focus. Several are named in `inCharge: [{id, title}]` with no focus, and
`leaves` keeps to the leaves below them. None leaves the whole-project
briefing as before (`server/internal/api/agent_context_charge.go`). Human
and agent tokens behave alike.

The `focus` block also carries, as titles:

- `waitsOn`: the unfinished nodes outside the focus that unfinished work
  inside it waits on (for a leaf focus, its own unfinished dependencies).
- `blocks`: the unfinished nodes outside the focus that wait on unfinished
  work inside it.
- `steps`: `[{id, title, stage}]`, the focus's steps in order (see Steps
  below), when the focus has children.

These live in `server/internal/agentcontext/across.go`, and each list is
named in the `untrusted` block when present.

### Steps

The Canvas shows one level: the steps under the opened node, ordered by what
they wait on. `GET /api/v1/projects/{pid}/roadmap/steps?root={nid}` gives the
same answer from the server, so the web, CLI, MCP and agents read one order.
It answers 200 with:

```json
{"root": <node view or null>,
 "ancestors": [{"id", "title", "ownerId"}],
 "steps": [{"node": <node view>, "stage": 0, "loop": null,
            "after": ["<step id>"], "links": {"<step id>": 1},
            "itemsInside": 3, "waitsOutside": [{"id", "title"}]}]}
```

- **Root.** `?root` opens that node; a leaf is its own one step. With no
  `?root`, a root-scoped agent token opens its root (when it is a node of the
  project), else a project with exactly one root opens that root, else
  `root` is null and the project's roots are the steps. `ancestors` is the
  opened node's path, root first, as `GET /roadmap/{nid}` gives it.
- **Lifting.** Every dependency in the project is lifted to the steps that
  hold its two ends. A link inside one step drops, and so does a link up or
  down one branch. A link from a step's work to a node under no shown step
  becomes `waitsOutside` on that step.
- **Order.** Steps that reach each other through their links form a loop
  group and share `loop` (numbered from 0 in order; null outside a loop) and
  a stage. `stage` is the longest path to the step's group over the groups.
  Steps come by stage, then group (by its first position), then position.
  `after` and `links` name the steps of other groups a step waits on, with
  their link counts, in step order. `itemsInside` counts the nodes below the
  step.

The order is the pure `roadmaptime.Steps` over the project's `ListRoadmap`
(`server/internal/roadmaptime/steps.go`, the same rules as
`client/lib/features/project/roadmap_step_flow.dart`); the handler is
`server/internal/api/roadmap_steps.go`. Errors: 400 for a malformed root; 404
for a project the caller cannot see or a root not in the project; 403
`agent_scope_denied` for a root-scoped agent token asking for a root outside
its subtree. The Go client has `RoadmapSteps`, the CLI `roadmap steps [--root
node-id] <project-id>`, MCP `roadmap_steps(project_id, root?)`.

**Drawing (web Canvas only).** The stages above are the Canvas's columns, so
column 0 is still "can start now". The order inside a column is for the
picture only, so it is not part of the shared contract. The client lays the
flow out in layers (`roadmap_flow_layout.dart` and
`roadmap_flow_layout_order.dart`, placed by `roadmap_flow_layout_box.dart`):
- A link that skips columns gets one lane per column it passes.
- Barycenter sweeps reorder each column to cross as few links as they can,
  with position as the tie-break; a loop group stays together.
- Each box moves toward the weighted centre of the boxes it links to,
  keeping a 24px gap.

The Canvas also adds steps to the shown layer: the "+ Next step" slot, and
"Add a step after" and "Add a parallel step" in a step's menu. It links two
steps when a step's handle is dragged onto another. These use the
create-node and add-dependency routes, which the CLI and MCP already offer.

## Target

Decided by the owner on 2026-11-21:

1. A person's tree is derived from the nodes they own; roles govern what a
   person may do, not which tree they see.
2. A personal tree is a default view, not a wall. Reads stay workspace-wide,
   which is how a manager opens any node.
3. A delegate may re-delegate descendants, not the node they were handed.
4. An agent token cannot change a node's owner; it files a proposal.

**Data.** `owner_user_id` stays the current responsible person. A new
append-only `insideout.roadmap_node_assignments` records node, from user, to
user, assigned by, note and time. `project_updates` gains a nullable
`node_id` and the kinds `node_delegated`, `node_handed_back` and `node_done`,
so the delegator sees delegation, hand-back and completion in the feed.

**One write rule in two places.** A SQL function
`insideout._can_write_node(node, user)` is true for the project owner, a
workspace admin, or a current workspace member who owns the node or any
ancestor of it. A store helper `requireNodeWriter` calls it, and so do the
insert, update and delete policies on `roadmap_nodes`, so the Go rule and the
database cannot drift. Inside their subtree a delegate may edit, add, break
down, move, attach evidence and re-delegate descendants. Moving, deleting or
reassigning the delegated root itself, validating, and replacing the whole
tree stay with the project owner and admins.

**Reads.** `GET /projects/{pid}/roadmap?root={nid}` returns one subtree with
an `ancestors` array for the breadcrumb; `GET /roadmap/{nid}` reads one node;
`GET /workspaces/{id}/roadmap/mine` returns the caller's topmost owned nodes,
each a root. Node views gain `rollup` (leaves done, validated, total,
earliest deadline) and `canWrite`.

**Writes.** `POST /roadmap/{nid}/delegate {toUserId, note}` sets the owner and
appends the assignment row and a project update. `POST /roadmap/{nid}/handback`
returns the node to its last delegator. An agent token is refused on both and
on an owner change through `PATCH`.

**Clients.** The web gains `/projects/:id/roadmap/:nodeId` with a breadcrumb;
tapping a card opens it; the node menu gains "Open as tree" and "Delegate
to"; write items hide when `canWrite` is false; a "Mine" toggle and the
signed-in landing list the caller's nodes. MCP and the CLI ship the same
slice at the same time: a root on `roadmap_list` and `roadmap_mine`; delegate
and a `members` lookup are CLI-only, since every MCP tool acts through an
agent-scope token that those routes refuse.

**Agents.** `agent-context --focus` returns only the focus subtree and answers
404 for an unknown node. An agent token may carry a root node and is refused
outside it.

## Status

Built (wave 2 of the review 5 remediation): the one write rule in SQL and its
policies, `canWrite` on node views, the subtree and single-node reads, the
focus-scoped agent context, the agent-token refusal on owner changes, owner
clearing on member removal, the owner of started work, the assignment
history, delegate and hand-back routes, node rows in the project feed, the
per-person `mine` read, roll-ups and subtree Progress, agent tokens carrying a
root node, and the history guard on a subtree delete; on the Go client, the
CLI and MCP, owner and acceptance edits, the subtree root, the node and `mine`
reads, delegation, its history and the member list. On the web: the
`/projects/:id/roadmap/:nodeId` route with its breadcrumb, a single card tap
that opens the node window immediately (0ms lag, with an explicit `>` chevron
on branches to drill into their subtree across Canvas, Groups, and Progress;
a task without sub-tasks shows its details there, with Edit and Add sub-task;
`roadmap_page_task.dart`), the "Open as tree", "Bookmark" /
"Remove bookmark", "Details", "Delegate to…" and "Hand back" menu items, and write items
shown only where `canWrite` (and, for move, delete, delegate and validate, the
plan-writer or parent rule) says they succeed
(`client/lib/features/project/roadmap_node_menu.dart`). The roadmap page's
"Mine" view lays out, as canvas bands, the caller's topmost owned nodes and
everything below them (`roadmapMine` in
`client/lib/features/project/roadmap_tree.dart`, from the node views'
`ownerId` and the signed-in user); the signed-in landing's "My work" lists
`mine` for each workspace, each item opening its tree
(`client/lib/features/dashboard/my_work_section.dart`). In an opened tree,
Mine shows the whole tree when the caller owns the opened root or any
ancestor above it (the ancestors' `ownerId`). A card and the node detail with
no owner of their own name the owner they inherit, "Owner: dana (via
Payments)", from the nearest owned node in the loaded list or, in an opened
tree, the ancestors (`roadmapInheritedOwner`). The canvas folds a
branch behind a chevron that shows how many nodes it hides, remembered for
the page session; every card's bar and "n of m done" come from the server
`rollup`, so validated counts as finished and every leaf below counts, not
only direct children. A delete asks once: it reads `/branch` first, names the
sub-tasks, finished tasks and evidence that go, and then sends `force=true` where
there is history. Only when history is recorded while the question stands does the
409 bring a second one; deleting the opened root opens its parent's tree, or the
project's whole tree for a top-level node. Known limitation:
in an opened tree the root's parent is not loaded, so a delegate who holds a
branch above it (but is not a plan writer) sees no Move, Delete or Delegate
on the opened root's card; they do it from the parent's tree. The slice
landed in wave 2 of the review 5 remediation
([execution plan](../plans/2026-11-21-rv5-remediation/2026-11-21-rv5-remediation.md),
[row detail](../review/2026-11-21-focused-review-5/40-remediation-plan.md)).
Update this page as each slice lands.

Surfaces (wave 3): the CLI carries the human-only node verbs too, `evidence
add` and `roadmap validate`, and the project verbs around the tree (`project`,
`project update`, `project delete`, `updates`, `update add`). MCP registers
no tool on a route the server keeps for a human: account deletion,
validation, Commit, the proposal decision, every delete (`roadmap_delete` is
gone), delegation and member roles. An agent reads and edits a project
(`project`, `project_update`, which refuses an owner change) and posts
updates (`update_add`).
