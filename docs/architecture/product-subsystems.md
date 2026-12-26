# Product subsystems

The subsystems added in the 2026-08 product arc, layered on
[backend.md](./backend.md) and [database-and-rls.md](./database-and-rls.md).
Each is a projection of the same `/api/v1` contract — one truth, many
views (PRODUCT.md principle 3).

## Version control (the human Commit)

- `prd_commits` (immutable; FORCE RLS) freeze a working PRD as a named
  version: primary audience, change summary, carried unresolved items,
  decision note, and a recorded section diff versus the previous commit
  (`internal/prdcommit.Diff`). Working versions stay the mutable `prds`
  row + numbered `prd_revisions` snapshots; there are no commit
  update/delete paths.
- Routes: `POST /prds/{id}/commit`, `GET /prds/{id}/commits`.
- Readiness (`internal/readiness`): per-audience gap disclosure with
  priorities (must clarify now / should clarify this version / validate
  later) and reader-facing reasons. Never a completeness score; never a
  Commit blocker — `carryIntoCommit` is the bridge to a "form a version
  now" Commit. `GET /prds/{id}/readiness`.
- Audience views (`internal/audienceview`): the Decision / Management /
  Delivery / Validation projections — ordered section picks with whys,
  rendered read-only in the web `/prd/{id}/view` page and as audience
  markdown via `GET /prds/{id}/export?audience=…`. Projections read the
  core; nothing per-audience is stored, so views cannot drift.

## Agent vocabulary

- `GET /api/v1/agent/context?project_id&mode&focus` — compact,
  focus-scoped context (`internal/agentcontext`): brainstorming /
  implementation / review shapes, never the whole graph. With a focus,
  implementation mode lists only the leaves of the focus subtree and the
  focus block carries its description and path (ancestor titles); an
  unknown focus answers 404. Every response
  embeds the vocabulary contract and an `untrusted` block naming the
  fields that hold text people wrote (data, not instructions).
- `POST /agent/checkpoint` and `POST /agent/propose` write typed
  timeline records (`agent_checkpoint`, `agent_proposal` kinds); a propose
  that fails validation writes nothing, because every item is checked
  before the first write.
  Agents never apply strategic changes and never Commit versions —
  `version` is surfaced from commits, human-only. The server enforces it:
  an agent-scope token is refused (403 `agent_scope_denied`) on the
  decision route, Commit, the admin routes, every delete and a node owner
  change, whichever client sends it ([agent token scope](./agent-token-scope.md)).
- Proposals may carry structured `items` (`proposal_items`: add_node
  with optional parent hint). `POST /agent/proposals/{uid}/decision`
  records the human accept/reject (`proposal_decisions`, the decision
  log: the row holds the latest decision, reversal allowed, history in
  the timeline) and `apply: true` on acceptance creates the items as real
  roadmap nodes, executed as the deciding human under their RLS context.
  The apply runs in the decision's own transaction and once per item
  (`proposal_items.applied_at`): a second accept builds nothing, a failed
  apply answers 500 and records no decision, and the response carries
  `appliedNodes`, always a list (empty on a repeat). The web updates feed
  asks for the apply once through this route and creates no node of its own
  (rv4-FEAT-02), so an accepted plan is built exactly once.

## Time-first roadmap

- `roadmap_nodes.deadline` (nullable — deadlines are commitments).
- Moving a node to `done`, from `pending` or `in_progress`, needs a linked
  `roadmap_evidence` row or a `completion_reason` on that update: any words,
  at most 2000 characters. The store enforces it for the API, CLI and MCP. The
  web edit form offers only the statuses the store allows from the present
  one, asks for the reason when the node has no evidence, and shows it where
  the evidence would be. A reason
  stored on an earlier completion does not cover the next close.
- A date is agreed between two sides and is late once its day is over in
  the workspace's time zone ([Deadlines](./roadmap-tree.md#deadlines)).
- `internal/roadmaptime`: pressure states (normal → near → high risk →
  overdue) and the Progress assembly — **Now admits deadlined work
  only**; in-progress items without a deadline surface as
  `needsDeadline`, with or without sub-tasks. Next caps at three by earliest
  deadline: tasks without sub-tasks, and a late one with them. The web's Bands
  shows the same three lists; `testdata/now_cases.json` is checked by both sides.
	`GET /projects/{id}/roadmap/progress` (`?root={nid}` for one subtree);
	node views carry `deadline` + computed `pressure` and a `rollup` over the
	leaves below (`roadmaptime.Rollups`, counting done and validated as
	finished, as Progress does); PATCH accepts `deadline` (a day, RFC3339, or `""`). The web
	picker sends the picked day at noon UTC (RFC3339), so every member reads
	the same calendar date.
	`GET /projects/{id}/roadmap/progress/stream` (SSE) writes that same
	payload as `event: progress` on connect and again whenever a roadmap
	node changes. `internal/progresshub` is the in-memory fan-out (one
	server instance, same bound as presence); the store notifies it after
	a committed node write and the handler re-reads the tree.

## Real-time collaboration

- `internal/presence`: in-memory per-project session registry (TTL
  pruned, change broadcasts). One server instance makes process-local
  state the honest v1.
- `GET /projects/{id}/presence/stream` (SSE): connecting registers the
  viewer (auth identity + per-tab client id); snapshots on join/leave;
  heartbeats double as TTL refresh; disconnect leaves. Non-members
  403. `GET /projects/{id}/presence` is the snapshot for CLI/MCP.
- Cursors: `POST /projects/{id}/cursor` broadcasts ephemeral
  `event: cursor` frames (session, name, x/y in canvas content space)
  on the same stream; nothing is stored; the web canvas renders other
  sessions as labeled pointers and drops them when presence leaves.
- Connections: a browser gives one server six HTTP/1.1 connections and
  every SSE stream keeps one. So the roadmap page alone holds the
  progress and presence streams. Node windows reload on the page's
  progress ticks, and a hidden tab releases its streams
  ([BUG-031](../issues/2026-11-22-bug-031-node-window-loaded-forever.md)).

## GitHub evidence loop

- Webhook `POST /api/v1/hooks/github` (`<prod-domain>`):
  HMAC-SHA256 verification against `INSIDEOUT_GH_WEBHOOK_SECRET`
  (constant time; unset → 503). `push`/`pull_request` deliveries
  resolve the repo's project via the SECURITY DEFINER helper
  `_projects_by_repo` (the webhook has no RLS identity) and re-run the
  commit sync as that project's owner.
- One repo, one project (rv4-COMP-05): linking canonicalises the URL, and a
  second project linking the same repo, in any letter case, gets 409
  `github_repo_already_linked`. With the App configured the repo must also be
  visible to the server (an installation covers it, or it is public), else
  400 `github_repo_not_visible`. `_projects_by_repo` therefore names at most
  one project, the earliest-created one with an owner; the bind check,
  webhook delivery and the token gate all ask it. Migration
  `20261018180000_github_repo_binding.sql` rewrites the URLs already stored to
  the canonical spelling (a one-way `UPDATE` that also moves `updated_at`),
  replaces the lookup and adds an index on `lower(repo_url)`; the index is not
  unique, so rows that already share a repo keep sharing it, and one-per-repo is
  enforced under an advisory lock in `store.SetProjectRepo`. The policy half
  (proof that the linker controls the repo) is an open owner decision.
- Commit sync reads GitHub with the holder's installation token, which also
  reads private repos, and anonymously otherwise; the server-wide
  `GITHUB_TOKEN` is no longer read by it (rv4-FEAT-04; only
  `insideout setup --check` reads it). The token never leaves the API origin.
- A deployment's creation is `activity`; only a successful `deployment_status`
  is `release` evidence (rv4-FEAT-07), so the App must deliver
  `deployment_status` events.
- The repo's committed `insideout.yaml` matching guide (scaffolded by
  `GET /projects/{id}/guide`, `insideout guide`, or the MCP `guide`
  tool) maps branches/labels/paths to roadmap nodes; matched leaves
  append idempotent evidence rows (`roadmap_evidence`, unique
  (node, kind, detail) so redeliveries write once). Evidence attaches
  to leaves only and never proves outcomes.
- GitHub App identity (`INSIDEOUT_GH_APP_ID` + private key, escaped or
  `_FILE`) mints installation access tokens (`internal/github` JWT +
  cache) to read the guide from private repos; public repos fall back
  to unauthenticated fetch.
