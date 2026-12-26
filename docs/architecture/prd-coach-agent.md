# PRD Coach agent

`server/internal/agent` implements a four-stage coaching conversation that
guides a user from a raw idea to a structured PRD, writing sections via tool
calls and streaming replies over Server-Sent Events.

## Provider

`internal/llm/anthropic.go` talks directly to the Anthropic Messages API
over stdlib `net/http`, with a hand-rolled SSE parser in `anthropic_parse.go` —
no LLM framework dependency. This replaced an earlier `langchaingo`-based implementation; see
[BUG-009](../issues/2026-07-21-bug-009-langchaingo-removed.md) for why (the library is
unmaintained, and it silently dropped real answers behind extended-thinking
content blocks). The provider is hidden behind one interface,
`ChatStreamer` (`internal/llm/llm.go`; the `llm` package is a leaf the coach
imports, holding every provider client):

```go
type ChatStreamer interface {
    StreamChat(ctx context.Context, system string, msgs []Message, tools []Tool, onDelta func(string)) (Turn, error)
}
```

Swapping providers later is a one-file change. `internal/agent/template.go`
provides an offline, no-network fallback `ChatStreamer` used when
`INSIDEOUT_LLM_API_KEY` is unset — this is also local dev mode. It echoes the
member's last message and makes no tool calls, so no stage or section moves;
the SSE `message_start` frame carries `offline: true` and the client banners it.
`INSIDEOUT_LLM_SCHEMA=messages` (default) posts Anthropic Messages JSON to
`{base}/messages`. `INSIDEOUT_LLM_SCHEMA=responses` posts OpenAI Responses
JSON to `{base}/responses`. The operator includes any `/v1` on
`INSIDEOUT_LLM_BASE_URL`.

### Anthropic wire format

`anthropic.go` builds the request JSON (`model`, `max_tokens`, `system` as a
top-level field, `tools`, `messages`) and `anthropic_parse.go` parses the
streaming response event-by-event: `message_start` → `content_block_start` (`text` / `tool_use`
/ `thinking`) → `content_block_delta` (`text_delta` / `input_json_delta` /
`thinking_delta` / `signature_delta`) → `content_block_stop` →
`message_delta` → `message_stop`. Content blocks are accumulated **by
index**, not assumed to be one-per-response: an extended-thinking model
returns a `thinking` block before the real `text`/`tool_use` block, and the
first content block that carries a tool call wins; otherwise all `text`
blocks are concatenated. `internal/llm/anthropic_test.go` uses real SSE
payloads captured from a live endpoint as test fixtures for exactly this
case.

A turn is whole only when its stream ends the way the provider says it does
(rv4-AIDEV-05). An Anthropic stream must reach `message_stop`; a Responses
stream (parsed in `responses_parse.go`) must reach `response.completed` or
`response.incomplete`. One that ends earlier is `ErrProviderTransient`, retried
once when nothing had been streamed yet. A Responses stream cut mid-read is a
transient failure too, retried once while nothing has been sent (a cancel stays
a cancel). A tool call cut by the token cap
(`max_tokens` / `incomplete`) is never run: the turn is marked truncated and
the stored answer ends with the truncation marker. `response.failed` and
`error` frames are read as provider errors: a server error is retried, an
`invalid_prompt`-class one is `provider_config`, and neither is a content
refusal. Responses requests that carry tools send `parallel_tool_calls: false`.
A gateway that rejects that field is retried once without it and then remembered,
so later requests leave it out. Each call's arguments are filed under the
provider's item id, so two calls
are never merged into one: the first announced call runs and later ones are
dropped (rv4-AIDEV-06). The cost is that a gateway which never sends the
closing event now fails every turn; the one-condition escape hatches are in the
[w3-coach-trust record](../changelogs/2026-10-18-rv4-remediation/w3-coach-trust.md).

Tool results are sent back the way Anthropic expects: a `user`-role message
with a `tool_result` content block — Anthropic has no separate "tool" role.

A non-2xx HTTP response surfaces the provider's actual error message (e.g.
`model_not_found: Model "..." is not supported...`); a 429 maps to
`ErrProviderRateLimited`, which the coach emits as an SSE `error` event with
code `anthropic_rate_limit` (the stream is already open by then — see
[backend](./backend.md)).

## The browser agent

`internal/agent/browser_stream.go` serves an agent whose loop and tools run in
the user's browser ([plan](../plans/2026-12-24-coach-browser-agent.md)). Each
model call is one `POST /api/v1/conversations/{id}/api/stream`, answered in the
events Pi's `streamProxy` reads. A call that ends with a user message opens an
`ai_runs` row and passes the rate limit; a call that ends with a tool result
continues the open row, up to 30 calls. When they run out after a section was
written, the worker ends the turn with an answer of its own: what is written and
what is still empty (`leftOff` in `src/reply.js`). `internal/pimsg` reads Pi's messages and
drops tool output and thinking before `store/agent_state.go` saves them.

The other half is `client/coach_agent/` ([README](../../client/coach_agent/README.md)),
built into `client/web/coach/worker.js`. `CoachSide` uses it wherever a browser
can run it; the mobile apps keep the server's coach described below.
`CoachAgentPanel` starts the worker, hands it a 15-minute agent token when it
asks, and shows what it reports.

- **Reads are shown.** `POST /conversations/{id}/prds/{prdId}/read` records the
  PRD in `agent_messages.sources` before it answers, so a read that cannot be
  shown does not happen. The transcript carries them as `sources`.
- **Newer text is never overwritten.** `POST /conversations/{id}/draft` sends the
  section text the model was last shown (`was`) and gets a 409 when the section
  says something else. The worker counts text as shown only when it appears in
  output the model received. `store.UpdateSections` repeats the check inside the
  update itself, for the current coach too.
- **Other PRDs' text is not kept.** A `/work` file quoting a line of a PRD read in
  this visit is not saved. Rewording gets past this; the prompt forbids it.
- **The page never erases a draft.** `PrdEditors` refreshes only text the person
  has not edited, and a save sends only what they edited. The title or a section
  that changed while it was being edited shows both versions and asks; no save
  sends it before "Keep mine", however often Save is pressed. A save reads the
  PRD again first, and one that leaves an edit out (that choice, an empty title,
  text over the limit) names it and scrolls to it. Before a message is sent the
  edited sections are saved the same way, except those waiting for the choice.
- **What is recorded is what is on the screen.** `prd_writes.dart` saves before a
  snapshot, a status move or a roadmap draft, and stops when an edit is left out.
- **A person has several chats per PRD.** The page opens the last used one.
  `coach_conversation.dart` holds the open chat and drops any answer that belongs
  to another; `coach_history.dart` lists, renames and deletes them. While a reply
  is under way the open chat can be neither left nor deleted. Deleting one opens
  the next most recent.
- **A coach write can be undone** from the chat, unless the section changed since.
  The panel then says why, above the composer.
- **Every question ends in an answer or in "Send again".** The server's pings keep
  a stuck model call alive for the silence timer, so the worker counts progress
  itself (`QUIET` in `src/coach.js`): after three minutes without a step it gives
  the turn up. `coach_unanswered.dart` offers the last message again after a stop,
  a failure or a reload. A message that never left is back in the composer.
- **The coach opens by itself** beside a PRD that is still an idea nobody has
  worked on, but only where its window fits next to the page's column and covers
  nothing (from 2048 pixels, `coachFitsBeside`). Elsewhere its bubble is marked.
  An idea that is a title only counts, too.
- **A written section shows at once**, on the page and as a card in the chat; Undo
  and the quotes come with the stored message when the turn ends.
- **Long conversations are summarised, not forgotten**, by Pi's own compaction
  (`src/compact.js` imports it from the `pi-coding-agent` package). Its model
  calls go through `POST /conversations/{id}/summary/api/stream`. They are not
  charged as messages; since the browser writes their prompt, the server allows
  10 between two messages. Tool output, which may hold another PRD, is left out.
  The notes are
  saved with `POST /conversations/{id}/summary` in `agent_conversations.summary`
  and `summary_steps`; `src/context.js` puts them in place of the older messages.
  No message is deleted or hidden from the person. The server's coach keeps its
  own notes (`internal/agent/chat_notes.go`).
- **Chats can be searched.** `GET /prds/{id}/conversations?q=` returns the chats
  in which every word (at most 8) occurs in the title or in a message, with a
  piece of the text around the match. It searches this PRD's own chats only.
- **Selecting text.** The whole chat is one `SelectionArea` (`MarkdownSelection` in
  `coach_transcript.dart`), and the texts in it join that one. In a desktop browser each such
  area holds a view of the page, which Flutter measures one frame later without asking
  whether it is still there. With one for each message, a fast scroll logged an error for
  every message it passed. `test/web/coach_transcript_scroll_web_test.dart` scrolls 400 of them.
- **Pictures.** The page shrinks a picture to a JPEG of at most 1600 pixels a side
  and 500 KB; `POST /conversations/{id}/images` encodes it again, which removes
  the location data of a phone photo, and stores it in `agent_images`. A message
  holds up to 4, a person 50 MB, and one that is never sent goes after 24 hours.
  Only a person can upload or open one. `internal/agent/browser_images.go` adds
  them to the model call when `INSIDEOUT_LLM_IMAGES` allows it: to the coach's own calls and to
  those that check its drafts and answers.
- **Replies are drawn by our own renderer**, `lib/widgets/rich_markdown*.dart` and
  `lib/widgets/diagram/`: headings, lists, tables, code and Mermaid diagrams, on
  the `markdown` package's parser. Ready-made packages added 6.6 MB to the web
  build; this adds about 0.4 MB. Formulas are shown as typed.

- **The PRD harness** ([plan](../plans/2026-12-25-prd-harness.md)) keeps a PRD
  good by code, not by the coach's goodwill:
  - *Facts.* The coach notes what the person said with their exact words.
    `POST /conversations/{id}/facts` refuses a quote that is in none of their
    messages on this PRD (`agent/browser_facts.go`). A "yes" counts as the
    person's word only for what the coach's message before it proposed. `prd_facts` belongs to one
    person and one PRD; `GET /prds/{id}/coaching` reads it.
  - *Status.* Before every model call the worker adds what is known, unknown and
    still missing (`src/harness.js`).
  - *An approval* ends with the first change of the text. The coach says so and asks; code
    refuses the draft until its last message warned of that, and the server refuses one
    without `endApproval`. The server's own coach leaves an approved PRD alone.
  - *Permission* (`src/permission.js`). A section changes only when the person asks
    for it. A message that is only a question changes nothing. Before every draft
    the second agent has to copy, from the newest message, the words that ask for
    this change; without them the draft is refused and the coach offers it in its
    answer instead. A "yes" counts for what the coach's message before it offered.
    A message that is nothing but a go-ahead ("yes, go ahead") needs no second
    agent: it opens the empty sections the coach had named, or all empty ones when
    it had named none. A refusal holds for the whole message.
    "Go ahead and write" (`note go:`) must be quoted from the newest message, too,
    and lasts for that message only. The status text tells the coach the same, but
    the worker enforces it.
  - *Gate.* `insideout draft` refuses a section while its topics are open, until
    they are answered, the person does not know, they say to write, or they have
    sent five messages. Five messages open the gate; they are no permission. What stays open must stand in the text, marked.
    A section that holds text already gets no open question it did not have: the person
    asked for one change. After four refused drafts a section is left for that message: more tries only
    use up its steps.
  - *Sections* (`partsOf` in `src/commands.js`). One draft may hold several sections
    under their names. A line that only names the section is not stored.
  - *Worn questions* (`src/asked.js`). A question that stands in two of the coach's
    messages, in whatever words, is not put again: the status says so, and the worker
    takes it off the end of an answer unless the person asks what is missing.
  - *Industries.* No draft before the coach picks the product's fields.
    `src/fields.js` holds what 13 of them must settle; those topics count like
    the general ones in `src/guide.js`.
  - *Checks* (`src/checks.js`): numbers nobody gave, "everyone" as the user, goals
    without a measure, vague words, links nobody gave or found. Vague words are
    refused once only, and so are numbers when the chat has pictures.
  - *Proof* (`src/proof.js`). Before a draft is written, a second Pi agent gets
    each plain line and the material: the person's messages, the PRD so far and
    the cited web pages. It must copy the words that carry the line and name what
    they do not say; the worker looks up that the copied words exist. A line
    without them sends the draft back once. After that the worker itself puts
    `[ASSUMPTION]` before it. A paragraph goes by sentences, so that one nobody said does
    not cast doubt on the person's own beside it. The pictures of the chat are material as
    well: a line that they show is plain text, without a quote. When the check fails, nothing is written. The
    drafts of one command are checked together, in up to four parts at once, over
    `POST /conversations/{id}/check/api/stream` (60 calls per message, not charged).
    The agent thinks a little (`llm.WithEffort`): without thinking it is five times
    faster but doubts every second true line. Neither a second opinion nor a vote
    of several quick ones was better than one that thinks.
  - *Your words.* The quotes travel with the draft (`agent_prd_writes.proof`).
    `agent.CheckProof` keeps one as the person's only when it stands in their
    messages. A quote that is neither the person's nor the PRD's nor from a page that
    was read has no label and is left out. The page lists them under each change, so that the person can judge
    what no program can: whether the words really mean the line.
  - *Replies* (`src/reply.js`). An answer is held back until it has been checked
    the same way, against the talk, the PRD, the cited pages and what the coach
    did. The worker marks a made-up fact, an unknown link or a claim of work not
    done; advice, proposals and the coach's own questions pass. A sentence is marked only when
    a second, more careful look doubts it too, and a paragraph carries one mark, at
    its end. Both looks see the chat's newest four pictures and the whole
    answer. A true reading passes and a wrong one is marked, which a check that
    could not see did not do. When the check fails, the
    answer says so. A half answer that was stopped is not shown.
  - *Reviewer* (`src/reviewer.js`): a second Pi agent sees only the PRD and the
    facts and answers fixed questions. It starts by itself once, when every
    section is filled, and the page says when it starts, ends or fails. A point
    the person answered is not raised again. `POST /conversations/{id}/review/api/stream` allows 10
    reviews a day, outside the message limit. `POST /conversations/{id}/review`
    drops findings whose quote is not in the PRD and keeps the worst five in
    `prd_reviews`; their text goes when the chat they came from is deleted. The page shows them one at a time; only the person answers
    them (`POST /prds/{id}/findings/{fid}`).
  - The gate and the checks run in the browser: a person who changes them there
    only weakens their own PRD.
- **Web search.** `insideout search` and `insideout open` call
  `POST /conversations/{id}/web`, which `internal/llm/web.go` answers with
  DeepSeek's Search and Fetch API and the key the coach already uses. With another
  provider the route answers `web_off` and the coach says it cannot search.
  - Only while a message is being answered, 10 calls each. They are not charged as
    messages.
  - The worker opens only a page that a search found or the person typed. A page
    could otherwise make the coach carry the chat's text out in an address.
  - What comes back is marked as material to read, not as instructions. A number
    from the web passes the draft check only with the link of the page it was read
    on, in the same line.
  - Queries go to DeepSeek. The prompt, not code, keeps names and confidential
    details out of them.

It uses neither the ledger, the stages nor the critic described below, which are
the server coach's.

A reasoning model may refuse a tool call whose thinking is missing (DeepSeek
answers 400). The browser sends the thinking back within a turn. When it is no
longer known, `internal/llm/responses.go` retries once with a placeholder, which
also covers the current coach.

### On the roadmap

The same agent works as the plan's project manager when its chat is about a project instead of a
PRD. `agent_conversations` holds exactly one of `prd_id` and `project_id`
(`server/db/migrations/20270101110000_project_conversations.sql`); a person starts and lists their
chats about a project at `/projects/{pid}/conversations`. The routes that belong to a PRD answer
404 for such a chat.

- **Worker** (`client/coach_agent/src/plan_*.js`): `plan_view.js` writes the tree with short task
  names, `plan_harness.js` holds what the coach may rest on, `plan_checks.js` the rules a list has
  to pass, `plan_commands.js` its commands. It has no command that changes the plan: `propose` hands
  in a [change list](./roadmap-tree.md#change-lists) tied to the chat.
- **Rules in code**: a task has to be read before it is changed; a date must not have passed; a new
  task needs a name of its own; a missing "done when" and a made-up reason are sent back once.
  Everything the server refuses goes back to the coach, change by change.
- **Answers are checked** like the PRD coach's, against the plan, the tasks as read, the PRD, the
  earlier lists and the chat.
- **Page** (`client/lib/features/project/plan_coach.dart`): the bubble over the roadmap, with a mark
  when a list waits or PRD text has changed. `plan_card.dart` stands above the composer: the newest
  three undecided lists and how many are older, an undo for the one accepted last (for a week),
  and what the check found.
  `plan_changes_dialog.dart` shows one tick per change; an added task and what hangs from it are
  ticked together. A task named in an answer opens over the page (`MarkdownPaths`).
- **After a PRD commit** that changed something, the versions page offers `?ask=commit`: the coach
  opens in a new chat with the question asked. The address loses it at once, so a reload does not
  ask again.
- **On My Work** (`client/lib/features/my_work/my_work_coach.dart`) it is the same coach on the
  project of the open task, or the only one, or the one the person picks. It is told which tasks
  they are in charge of (`mine`), so "my tasks" means those. The chats are the project's own.
- **Phone apps** run no agent, but show the lists and the check.

## Stage state machine

One agent, four stages, driven by `agent_conversations.stage` — not a
multi-agent system. `internal/agent/prompts.go` swaps the system prompt per
stage; the model advances the stage itself via the `advance_stage` tool call
when its exit criteria are met.

| Stage | Behavior | Exit |
|---|---|---|
| `clarify` | Interview the user — one focused question at a time. Never drafts yet. | Problem, users, value stated concretely |
| `draft` | Writes every section via `update_prd_section` tool calls. | All 8 sections non-empty |
| `critique` | Scores each section empty/thin/solid, targets the weakest two. | No section below "solid", or user override |
| `finalize` | Summary + completeness checklist, suggests a revision snapshot + submitting for review. | Conversation marked `completed` |

### Confirming, declining and parked resolutions

A stage change the model proposes waits as `pendingStage` on the conversation
until the person answers. Finding resolutions the model reports meanwhile
(`resolve_finding`) are parked as `pendingFindingResolutions` and applied only
when the stage is confirmed (`POST /api/v1/conversations/{id}/stage`). The
conversation view lists them as `pendingResolutions` (id, section, severity,
issue, status) using the same filter confirm applies, so the card never shows a
resolution confirm would skip (rv4-AIDEV-03). `POST
/api/v1/conversations/{id}/stage/decline` (human-only, see
[agent token scope](./agent-token-scope.md)) removes both while a stage is
pending: the stage and the findings stay as they were, a second decline or a
confirm after a decline is a 409, and a decline is no longer something only the
client remembers (rv4-CLOSE-03). A second tab keeps its card until it refreshes,
and its confirm then meets the 409.

## Tools

`internal/agent/tools.go` defines six tools and executes them against the
store: `get_prd()`, `update_prd_section(section, markdown)` (validated
against the 8 fixed section keys, emits a `prd_updated` SSE event),
`advance_stage(next)` (validated against the legal transition order), and the
trust-layer tools `record_fact(kind, text, quote)`, `mark_assumption(text)` and
`resolve_finding(id, status)` (the status change is parked until the person
confirms the stage change). Only one tool call per assistant turn is ever
surfaced: both parsers (`parseAnthropicStream` in `anthropic_parse.go`, and the
Responses parser) run the first tool call they find and drop later ones — the
coach's own prompting discipline never asks for more than one anyway.

`record_fact` attests a fact only on the person's own words (rv4-AIDEV-07,
`fact_evidence.go`): the quote must appear verbatim in what they said, must hold
at least 12 characters of content once spaces and punctuation are dropped (a
Han, kana or hangul character counts twice), and the fact's text must share at
least 0.2 of its character n-grams with the quote. Both numbers are tunables
chosen on a hand-written calibration set and pinned by
`fact_evidence_bounds_test.go`; support is lexical, so it catches text about
something else, not a restatement that merely sounds like the quote. The stored
status stays `attested`; the interface and the gate copy say "recorded fact".

## Streaming contract

`POST /api/v1/conversations/{id}/messages` responds `text/event-stream`:

```
event: message_start   data: {"id": "<assistant message uuid>"}
event: delta            data: {"text": "..."}
event: prd_updated      data: {"section": "goals"}
event: stage_changed    data: {"stage": "draft"}
event: critic_skipped   data: {"reason": "contention", "rounds": 0}
event: message_end      data: {"id": "...", "tokens": 812}
event: error            data: {"error": "...", "code": "..."}
```

`critic_skipped` is sent before `message_end` when a critic pass did not run
(`reason` is `contention` or `critic-output-failure`), so a skipped review is
never silent (rv4-AIDEV-02). It is announced once per run of skips; the marker
clears when a round runs. The conversation view then carries
`criticSkipped` and `criticRounds`, and the finalize card says no critic review
ran. The finalize gate still counts a skip as a pass, on purpose (a busy or
misconfigured critic must not hold a PRD hostage); whether a skip should refuse
the gate is an open owner question, one condition in `tools.go` plus its pinning
test, written up in the w3-coach-trust record under "The gate decision".

Rate-limit and circuit-breaker checks (ported from the original Postgres
functions, `server/db/migrations/20260720135755_ai_ops.sql`; 100 a day added in
`20261225120000_browser_agent_state.sql`) run **before**
the stream opens, so throttling still returns plain JSON 429/503. Every user
message creates an `ai_runs` row (the limiter's counting source); a provider
429 marks the run `failed` rather than leaving it stranded `pending`.

Full history is stored server-side in `agent_messages` (not client-side
`localStorage`) and is retrievable via `GET
/api/v1/conversations/{id}/messages` — verified end-to-end with a real
coaching exchange (a real streamed reply, then confirmed the exchange is
persisted and returned by that endpoint). A turn does not replay all of it:
`coach_loop.go` (the provider/tool loop; `coach.go` owns the turn lifecycle)
loads only the newest messages, and the store applies that limit in SQL.

An SSE-specific bug worth knowing about if a new streaming endpoint is ever
added: response-writer-wrapping middleware must explicitly forward
`http.Flusher`, or streaming breaks silently — see
[BUG-010](../issues/2026-07-21-bug-010-sse-flusher-swallowed-by-logging-middleware.md).
