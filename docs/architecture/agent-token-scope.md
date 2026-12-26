# Agent token scope

Design for rv4-FEAT-01 and rv4-AIDEV-04 (review 4, plan row 2.5), with the output
fencing of rv4-AIDEV-01 and rv4-AIDEV-08. Written before the code; the tests and
the changelog fragment (`docs/changelogs/2026-10-18-rv4-remediation/w2-agent-scope.md`)
record what shipped.

## Problem

PRODUCT.md says agents "cannot directly apply strategic changes, Commit a product
version, or Merge a Product Branch". Nothing enforces it. `insideout-mcp` calls the
same `/api/v1` routes as the web with the user's own access token, the server
accepts any valid token on every route, and the MCP registry lists all 52 tools.
One session can `propose`, `proposal_decide` with `apply`, then `commit`. The
"agent vocabulary" is prose in `SKILL.md`.

## Scope model

A token has one of two scopes.

- `full`: the claim is absent. Every token issued before this change, every browser
  cookie and every saved CLI login is `full`, so nothing already issued breaks and
  no migration is needed.
- `agent`: the JWT carries `"scope":"agent"`. Same secret, same `sub`, same expiry
  rules. Any other `scope` value is rejected (401), so a scope added later never
  falls back to full power on an older server.

An agent token is minted by `POST /api/v1/agent/token`: authenticated, deliberately
not under `/auth` (it needs no throttle table), and answered `{accessToken,
expiresAt, scope}` with no cookie and no refresh token. The body may name a
`rootNodeId` (see "A token confined to one subtree" below). Its lifetime is the
access-token lifetime (`INSIDEOUT_ACCESS_TTL`, default 15 minutes). The route is
itself human-only, so an agent token can never mint another one or widen itself.

## Where it is stored and checked

Stored in the signed token only: no table, no migration (the reserved slot
`20261018130000_agent_token_scope.sql` stays unused).

Checked in one place. `requireAuth` is the only code that verifies an access
token, and every authenticated route, including `requireAdmin`, goes through it.
After verifying, it looks up `r.Pattern` ("METHOD /path", set by the mux) in a
central table, `agentRoutePolicy` in `server/internal/api/agent_scope.go`:

- `full` tokens pass unchanged.
- `agent` tokens pass only on a route marked agent-allowed. Everything else is 403
  with code `agent_scope_denied`. A pattern missing from the table is treated as
  human-only (fail closed), and a route-table test fails the build when a
  registered route has no entry, or an entry has no route.
- The scope rides on the request context, and `withLogging` records `scope=agent`.

Curl, the web client and any other client meet the same wall: it is the server's
rule, not the MCP binary's.

## What each scope may do

The agent scope is exactly the routes the MCP tools call and the ten the
browser coach's worker uses, minus the human-only ones below, nothing wider: 62
of the 101 authenticated routes (the mint route included). A route joins the
agent list only when a tool needs it.

Agent-allowed: `GET /me`; workspaces (list, create, join, read
`GET /workspaces/{id}`, edit `PATCH /workspaces/{id}`); projects (list, create,
read `GET /projects/{pid}`, edit `PATCH /projects/{pid}`, the paged updates
feed `GET /projects/{pid}/updates`, posting and editing an update);
ideas (list, create, update, convert); PRDs (the workspace list
`GET /workspaces/{id}/prds`, read, update, view, readiness, export,
commits list, revisions list, create and restore, move to another project, and
`POST /prds/{id}/status` to `draft` or `reviewing` only; its text and status
are closed to an agent while the PRD is approved: 403 `prd_approved`); roadmap (list, with an optional `?root=` subtree, one-node
read `GET /roadmap/{nid}`, the caller's own tree `GET /workspaces/{id}/roadmap/mine`,
a node's owner history `GET /roadmap/{nid}/assignments`, add, update, move,
dependencies, guide, progress, the ordered steps `GET /projects/{pid}/roadmap/steps`,
evidence read) and
the four AI build/expand routes; repo bind and GitHub sync;
`agent/context`, `agent/checkpoint`, `agent/propose`; the presence snapshot;
the caller's own coach conversation (its model route, state, messages, PRD search,
recorded read, section draft and summary) and the list of their chats on a PRD.

`GET /workspaces/{id}/members` answers an agent token without e-mail addresses. Three agent-allowed routes refuse an agent token part of the way, in the handler,
with the same 403 `agent_scope_denied` (rv5-FEAT-02): `POST /prds/{id}/build/confirm`
builds onto an empty roadmap only, whatever count or `force` it sends (the check
runs inside the replace's per-project lock), and `PATCH /roadmap/{nid}` refuses a
non-empty `completionReason`, the human's override for done without evidence, and
any `ownerId` (owner decision 4, 2026-11-21: owning a node grants write rights
over its subtree, so an agent files a proposal instead), and `PATCH /projects/{pid}`
refuses any `ownerId`, null included (rv5-PARB-04: an owner change is a human
decision). `PATCH /prds/{id}` and
`POST /prds/{id}/status` refuse an agent token an approved PRD with 403 `prd_approved`:
a person approved that text, so the agent files a proposal. On any other PRD the write
names the version the handler read, so an approval in between refuses it. The browser
coach writes on its person's word through `POST /conversations/{id}/draft`; into an
approved PRD only with `endApproval`, else 409 `prd_approved`. An agent still moves a
node to done when it has evidence. A proposal about no node stays a plan-writer
right (BUG-020); a proposal that names a `nodeId` may be filed by anyone who may
write that node (owner decision 7), so an agent acting for a delegate proposes
an owner change inside the delegate's subtree. A root-scoped token must name a
node inside its root, and refuses a proposal with no node. Deciding stays a
plan writer's, on the human-only route.

Human-only (the rest, and part of the status route): delegating a node and handing it back
(`POST /roadmap/{nid}/delegate`, `POST /roadmap/{nid}/handback`, owner
decision 4); proposal decision (`POST /agent/proposals/{uid}/decision`);
Commit (`POST /prds/{id}/commit`); all six `/admin/*` routes (`signup_mode`,
`invite_*`, the mail probe); every `DELETE` (ideas, PRDs and the count before one, roadmap nodes, projects,
updates, workspaces, members, coach chats); member roles; `PATCH /me`; the other
coach conversation routes (among them starting and renaming a chat, undoing
what the coach wrote, and uploading and reading pictures); evidence entry and validation; the SSE streams and cursor;
the read no tool calls (`GET /ideas/{iid}`); `POST /prds/{id}/status` to `approved` or `rejected` (a workspace-admin
review gate, so an agent holding an admin's token cannot approve its own
submission); and `POST /agent/token`.

Password flows are the public `/auth/*` routes. They take no access token, so a
scope cannot gate them, and an agent token gives no extra reach there (a reset
needs the emailed token, a refresh needs a refresh token, which agent tokens do not
have). The MCP profile drops the password tools so a password never enters the
conversation.

## A token confined to one subtree

`POST /agent/token {"rootNodeId": nid}` (rv5-TREEB-05) mints an agent token
whose signed `root` claim names a node the caller can see (404 otherwise; 400
for a malformed id); the answer echoes `rootNodeId`. Only an agent token may
carry a root: a full token with one, or a root that is not a node id, is
rejected (401). The token's reads stay workspace-wide (owner decision 2), but
its node writes stay inside the root and the nodes below it: `PATCH
/roadmap/{nid}`, `POST /roadmap/{nid}/move` (the node and its new parent),
`POST /projects/{pid}/roadmap` (the parent; a new root is outside),
`POST /roadmap/{nid}/dependencies` and `DELETE /roadmap/{nid}/dependencies/{did}`
(the waiting node only; the node waited on may lie anywhere in the project),
`POST /roadmap/{nid}/expand` and `/expand/confirm` answer 403
`agent_scope_denied` for a node outside (404 for a node the caller cannot see,
as without a root), and `POST /prds/{pid}/build/confirm`
refuses a root-scoped token outright, since a rebuild replaces the whole tree.
The check is `agentRootRefuses` (`server/internal/api/agent_root.go`) over
`Store.NodeInSubtree`; it runs in its own transaction before the write's, so a
concurrent move can slip a node out between the two (a recorded shortcut).

Reads default to the root too, so the agent sees what its human cares about
first. When the root is a node of the requested project and the request names
no root or focus:

- `GET /agent/context` focuses on the root.
- `GET /projects/{pid}/roadmap` and `/roadmap/progress` read the root's
  subtree (`requestRoot`, `server/internal/api/roadmap_steps.go`).
- `GET /projects/{pid}/roadmap/steps` opens the root.

An explicit `?root` on the list and Progress still reads anywhere in the
project (owner decision 2). On `/roadmap/steps` a `?root` outside the token's
subtree answers 403 `agent_scope_denied`, because the steps route is how an
agent walks its own level. A token without a root, and a full token, briefed
with no focus, open on what the human is in charge of
([roadmap tree](./roadmap-tree.md), "Agent context focus"). The MCP binary
asks for a root when `INSIDEOUT_AGENT_ROOT` names one
(`apiclient.AgentScopedTo`, called from `server/internal/mcpserver/server.go`);
the held token is keyed by server, user and root.

## A proposal's author cannot decide it

An agent proposes through an agent-allowed route, so the agent actor is the author
of every proposal it files. The decision route is closed to that whole actor kind.
This is stricter than "not the same actor" and needs no per-proposal bookkeeping:
the store sees user ids only, and the agent runs under the user's id, so comparing
ids could never tell them apart. `store/proposal_decisions.go` is unchanged.

## MCP profile and exchange

`insideout-mcp` keeps holding the user's credential only to trade it. For every
tool call it resolves credentials as before (INSIDEOUT_TOKEN, the saved login, an
in-process sign-in), and if the token is a full-scope JWT it calls
`POST /agent/token` through the credential's own client (so the saved session
renews as usual) and sends the tool call with the agent token alone. The agent token
is cached (one slot, keyed by the server and the user) until it is about a third of
its life from expiry, then minted again; signing in or out drops it. A failed
exchange is a tool error: it never falls back to the full token. A server that
predates the route answers 404, and the error says to update the server before the
MCP binary. A token that already carries a scope (an agent token handed to the
process as `INSIDEOUT_TOKEN`) is sent as it is, and the server decides.

The registry follows the credential. When the credential in use is a JWT (at
startup, or right after an in-process sign-in), the profile removes the password
tools (`auth_register`, `auth_login`, `auth_forgot_password`,
`auth_reset_password`). The passwordless sign-in tools stay so an unauthenticated
process can still be signed in. A token that is not a JWT cannot carry a scope and
no InsideOut server accepts it, so it is passed through unchanged and the registry
stays whole. No tool is registered for a human-only route (rv5-COMP-03,
rv5-PARA-07): every tool acts through an agent-scope token, and before a login it
answers 401, so Commit, the proposal decision, the admin writes, every delete,
delegation, hand-back, member roles, profile edits, account
deletion and validation could never succeed there. They are CLI and web verbs.
`signup_mode` stays as the public read of `GET /auth/config`.

## Fencing and labelling

User-writable text in tool output is data, not instructions. Three outputs carried
it bare (review 4: AIDEV-01 for the coach, AIDEV-08 for the MCP tools); each now
rides in the `<prd_data>` fence the coach's system prompts already explain.

- Coach tool `get_prd` (`agent/tools.go`) returns `{title, sections}` with the title
  and every written section fenced (`fenceData`); an unwritten section stays `""`,
  which is how the coach tells it has to write it. The JSON is encoded without
  HTML escaping, because `\u003c` would hide the fence tag the prompt names. The
  stage-gate error quotes the offending segment fact, fenced. The tool description
  says so.
- `agentcontext.Assemble` keeps its values and adds an `untrusted` object: a notice
  that the listed fields are data and the paths of the fields that hold people's
  text (`projectTitle`, `version.name`, `productArgument`, `prdCore`, `focus.*`,
  `leaves[].*`, `prdTitle`), each declared where the field is built. A test fills
  every entry point with a marker and requires every place a marker lands to be
  declared, and every declared path to hold one. It also exports `Neutralise` and
  `FenceData`, the one fence rule reachable from outside package `agent`; a parity
  test pins it to `agent.fenceData`, whose file this cluster does not own.
- `mcpserver/fence.go` wraps every successful product and admin tool result: a
  one-line label naming the tag and saying the text is data, not instructions, then
  the answer inside one fence. The API's JSON writes `<` as `\u003c`, which a plain
  scan for the tag misses, although a model decoding the string reads the tag, so a
  JSON answer is decoded, cleaned in every string and key, and written back (numbers exact, keys
  alphabetical, `<` and `&` unescaped); any other text, such as an export or a
  guide, goes through the literal-tag rule. The `agent_context` and
  `roadmap_evidence` descriptions and the server instructions say the same.

The auth tools answer in the server's own words and are not fenced. Error results
carry the server's message and are not fenced either.

## Limits, said plainly

- An agent that can read the user's saved config file or environment holds the full
  credential and can use it directly. The scope protects against an agent confined
  to MCP tools, against prompt injection steering such an agent, and against a
  leaked MCP-process token. Running the agent without the user's home directory is
  the hardening beyond this.
- The agent acts under the user's id, so audit rows still carry the user. Logs add
  `scope=agent`; per-row actor attribution is out of scope here.
- A process with no credential keeps the whole registry until it signs in, so it can
  still sign in or register; the first sign-in narrows it (`notifications/tools/list_changed`).
- A cached agent token outlives a server secret rotation or a client clock skew for at
  most one token life; the next 401 or the renewal point clears it.
- Deploy the server before the MCP binary: a new binary against a server without
  `POST /agent/token` fails every tool with the 404 hint above.
- The CLI's `context` and `evidence` verbs print the API's JSON as it is. The `untrusted`
  block rides in it, but the CLI does not fence (its files are outside this cluster).
- Single-user workspaces: the owner is also the author. The strict default
  (an agent token never decides) holds; DEFERRED_OWNER: should an agent token be
  allowed to decide a proposal when the human owner is also the author in a
  single-user workspace, or must decisions always require an interactive human
  session?

## Verification

Real PostgreSQL through the whole handler chain, with agent tokens built by the test
itself so the red run exercises today's server: an agent token is refused on
decision, commit, `PUT /admin/settings`, invitations, deletes and the mint route,
passes on allowed reads, and the author-actor case (agent proposes, agent decides:
403, human decides: 200). The route-table test fails the build for a route with no
policy entry. Client side: the exchange, its cache, renewal and failure modes
(`apiclient`), and the profile that removes the withheld tools (`mcpserver`), each
mutation-tested. Fencing: hostile titles, sections and facts through `get_prd` and
the stage gate against a real store; a marker sweep over `Assemble`; and a sweep of
every non-auth MCP tool against a hostile API. Then a live server, `curl`, and the
built `insideout-mcp` over stdio with `INSIDEOUT_ACCESS_TTL=3s` to prove re-minting.
