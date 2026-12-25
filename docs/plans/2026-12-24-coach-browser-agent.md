# 2026-12-24 — The coach runs as a Pi agent in the user's browser

**Status:** approved by the owner on 2026-12-25. Slice 1 is merged
(#54). Slice 2 is built on `feat/coach-browser-panel`; slices 3 and 4 are not
started.

**Goal:** the web coach is a real agent with its own small workspace, needs no
install, and acts only as the signed-in person. It reads other PRDs when useful
and always shows which ones ("Read: …" links); their content enters this PRD
only if the user agrees. An in-server version of that reading was built on
`feat/coach-reads-past-prds` and never merged; slice 2 reuses its links.

## Pinned versions

| Package | Version | Licence | Use |
| --- | --- | --- | --- |
| `@earendil-works/pi-agent-core` | **1.11.0** | MIT | the agent loop |
| `@earendil-works/pi-ai` | **1.11.0** | MIT | model messages and streaming |
| `@earendil-works/pi-coding-agent` | **1.11.0** | MIT | its compaction only |
| `just-bash` | **3.6.5** | Apache-2.0 | simulated shell and files |
| `esbuild` (build only) | **0.28.2** | MIT | bundles one worker file |

These are the versions the prototype ran. `package.json` holds them exactly
(no `^`), the lockfile is committed, and an upgrade is its own change.

## How it works

1. The PRD page shows "Loading coach…" and starts one Web Worker, about 0.4 MB
   compressed. It holds Pi and just-bash.
2. The worker gets a 15-minute agent token from the existing
   `POST /api/v1/agent/token`. That token cannot commit, approve, delegate or
   delete.
3. Each model call goes to a new server route, which adds the provider key,
   checks the user's daily limit and streams the answer back. The key never
   reaches the browser.
4. The agent's shell has one extra command, `insideout`, which calls our API.
   Other sites stay blocked by the page's current security policy.

## What we save

| Table | Change |
| --- | --- |
| `agent_conversations` | reused |
| `agent_messages` | add `step`, unique per conversation, and `payload`, Pi's original message without tool output |
| `agent_files` | new: the workspace files of a conversation, with size limits |
| `agent_conversations.summary`, `summary_steps` | notes that stand in for the first messages of a long conversation |
| `agent_actions` | new, in slice 3: waiting, running, done or failed, so nothing runs twice |

State is saved after each step and restored when the page opens again. A second
tab with old state is refused. Tokens and keys are never saved. For other PRDs
we save which ones were read, not their text. The agent does not run while the
tab is closed.

## Rules the server enforces

A user can change code in their own browser, so the server, not the worker,
decides: what the token may do, the daily limit, which PRDs were read, and that
only a person can commit.

## Slices

1. [x] Server: model route with the daily limit, saved steps and files.
2. [x] Browser agent: reads PRDs and drafts the open one. The mobile
   apps keep the current coach.
   - [x] Page: several chats per PRD (list, new, rename, delete), both versions
     of a section edited on two sides, and Undo wired to the page.
   - [x] Rendering of tables, code and diagrams; pictures; search in chats; the
     coach as a bubble with a window.
   - [x] Joint live check with the server, the worker and a real model in
     Chromium, WebKit and Firefox.
3. [ ] Roadmap changes, each confirmed by the user in the chat.
4. [ ] Phone apps.

Each slice is done after tests on real PostgreSQL and a live streamed turn.
Slice 2 was run in Chromium, WebKit and Firefox and on a slow connection. A real
phone and a real screen reader are not tested.

## What slice 1 settled

- **One message, many calls.** A user message opens one `ai_runs` row. The model
  calls that follow a tool result reuse it, up to 30 per message, and are not
  charged again.
- **The daily limit covers all AI requests of a user**, the current coach and the
  roadmap planner included, in a rolling 24 hours. The limits of 10 a minute and
  60 an hour stay.
- **The server drops tool output before saving**, because it can hold other PRDs.
  After a reload the agent runs a command again if it needs the output. Files the
  agent writes are kept as written, so slice 2's prompt must keep other PRDs'
  text out of them.
- **Pi puts the prompt and tools in a leading `system` message.** The server
  replays those for the model and refuses to save them, so saved history never
  carries instructions. The browser leaves them out when it saves.
- One tool call per model call, as the current coach does. Several at once is a
  speed-up for later.

## What slice 2 settled

- **The model must have seen text before replacing it.** The review showed that
  reading and drafting in one command, or reading past the output limit, replaced
  edits the model never saw. "Seen" now means "was in the output it received".
- **Notes do not keep other PRDs' text**, enforced by whole lines, not only by
  the prompt.
- **The new coach has no facts ledger, stages or critic.** Its rules are in its
  prompt. It is the default in browsers; the mobile apps keep the server's coach.
- **Compaction is Pi's own.** Its package exports only the whole command-line
  agent, which needs Node, so the worker imports the compaction file directly. Its
  model calls are not charged, so the server allows 10 between two messages.
- **Thinking is not saved**, so an old tool call goes back with a placeholder.
- **Speed is the provider's.** Most model calls take 1 to 8 seconds, but the same
  request took 5 to 38 seconds in a direct test, and one call passed 70. The panel
  shows "Thinking…" and Stop meanwhile.

## Owner decisions

- [x] Design approved, 2026-12-25.
- [x] Daily limit: 100 messages per user for now, 2026-12-25.
