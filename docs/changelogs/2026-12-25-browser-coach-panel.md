# 2026-12-25 — A new coach that runs in the browser

**Scope:** slice 2 of [the browser coach](../plans/2026-12-24-coach-browser-agent.md).

## What changed

- On the web the PRD page's coach is an agent inside the page, with nothing to
  install. It shows "Loading coach…" while it starts. The mobile apps keep the
  server's coach.
- The new coach finds and reads the workspace's other PRDs, always with a
  "Read: …" link, and drafts sections of the open one. It cannot commit, approve,
  delegate or delete.
- It never replaces text it has not been shown, and does not keep other PRDs'
  text in its notes.
- It keeps long conversations: notes made by the model stand in for the older
  messages, which stay saved and visible.
- New routes: `POST /conversations/{id}/summary` and its `/api/stream`,
  `GET /conversations/{id}/prds`,
  `POST /conversations/{id}/prds/{prdId}/read` and
  `POST /conversations/{id}/draft`. An agent token may use them, and may now read
  the messages of its owner's own conversation.
- **Four migrations must run before this server starts:**
  `20261225180000_agent_message_sources.sql`, `20261225200000_agent_summary.sql`,
  `20261225220000_chat_history.sql` and `20261225230000_agent_images.sql`.

## The coach's window, rendering and pictures

- The coach is a bubble that opens a window to move, resize and close. On a phone
  the window fills the screen. Nothing shows commands or files.
- Replies show headings, lists, tables, code and Mermaid diagrams (flowcharts,
  sequences, charts and the rest), drawn by our own code. A table or diagram can
  be enlarged. Formulas are shown as typed.
- A message can carry up to 4 pictures: chosen, pasted or dropped. The coach looks
  at them when the model can (`INSIDEOUT_LLM_IMAGES`). The mobile apps show them
  but cannot attach one.
- Chats has a search box. It finds words in titles and messages of this PRD's
  chats and shows the text around the match.
- After Send, New chat or opening a chat the cursor is in the message box.
- Asked for one section, the coach writes that one and no other.
- At the daily limit there is one notice, not a second one saying "retry shortly".

## Chats and unsaved text on the PRD page

- The coach's window shows the chat's title and two buttons, Chats and New chat.
  Chats lists the person's own chats on this PRD, last used first, to open,
  rename or delete. While a reply is under way the open chat stays open.
- A late answer for one chat no longer lands in another. A chat deleted in
  another tab gives way to the current one, and the page says so.
- A section that changed while the person was editing it shows both versions:
  "Use the other version" or "Keep mine". Save keeps theirs.
- Edited sections are saved before a message is sent, never one still waiting
  for that choice. A save sends the title only when it changed, and nothing when
  nothing did.
- Undo of a coach write updates the page.
- The closed window is out of the Tab order, opening it moves the focus in and
  closing it back to the bubble. Escape leaves Chinese or Japanese input alone.

## Fixed for the current coach too

- A PRD save that lands while the coach is writing is no longer overwritten.
- The other way round too: a person's save keeps a section the coach wrote at the
  same moment, and Save shows a change made in another tab instead of replacing it.
- Undo also restores a section longer than today's limit.
- Deleting a chat also clears the provider's error text of its runs, which can
  quote the message.
- Chat search works behind a pgbouncer.
- A coach draft no longer replaces text the person is still typing. A save sends
  only the sections they edited.
- Reasoning models that refuse a tool call without its thinking no longer fail the
  turn (DeepSeek answered 400).
- A message over 10,000 characters now says so.

## Closed gaps from before

- Leaving the PRD page with unsaved edits asks first
  ([record](../issues/2026-12-25-prd-unsaved-edits-on-leave.md)).
- With a screen reader on, text boxes keep the focus. Tooltip bubbles do not show
  then; their names are still read out
  ([record](../issues/2026-12-25-coach-composer-screen-reader.md)).
- Roadmap and commit queries work with `pgbouncer=true`
  ([record](../issues/2026-12-25-store-tests-behind-pgbouncer.md)).

## Verification

- Full server suite on real PostgreSQL, all Flutter tests, the web tests in Chrome
  and the agent's own tests.
- Live with a real model, by mouse and keyboard, in Chromium, WebKit and Firefox:
  a photo of a whiteboard read, Chinese included, and the goals section written
  from it; a new chat; search; reopening; and half-typed text kept over a reload.
  No console or security policy errors.
- Also live: a connection lost mid-reply, two tabs, Undo, a throttled connection,
  and a 48-message chat summarised, continued and reloaded.
- At phone width in Chinese: opening, the message box and the list of chats.
- All diagram and table kinds look the same in the three browsers.
- Independent reviews of both parts; those of their findings that could lose text
  have tests.
- A phone-sized touch browser with an iPhone's identity: opening, attaching, and
  Enter adding a line. A HEIC photo works in WebKit; Chromium cannot read one and
  says so. A photo stored sideways arrives upright.
- Chinese typed through an input method (Chromium's own test interface): Enter
  while composing sends nothing, Enter afterwards sends once.
- The migrations: first on a restored copy of the development database, then on the
  database itself. Every table that existed kept its rows; the messages were
  compared with the backup and are identical.
- **Not tested:** a real phone and a real screen reader.
