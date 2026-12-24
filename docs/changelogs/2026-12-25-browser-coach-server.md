# 2026-12-25 — Server side of the browser coach, and a daily AI limit

**Scope:** slice 1 of [the browser coach](../plans/2026-12-24-coach-browser-agent.md).
Nothing in the app uses the new routes yet; the current coach works as before.

## What changed

- `POST /api/v1/conversations/{id}/api/stream` makes one model call for the agent
  in the user's browser and streams it in the format Pi 1.11.0 reads. The
  provider key stays on the server.
- `GET` and `POST /api/v1/conversations/{id}/state` restore and save the agent's
  messages and files. A second tab with old state gets a 409. Tool output is
  dropped before saving.
- **All AI requests now share a limit of 100 per user in 24 hours**, on top of 10 a
  minute and 60 an hour. This applies to the current coach and the roadmap
  planner too. The app words that wait in hours, in English and Chinese.
- Migration `20261225120000_browser_agent_state.sql`: `agent_messages.step` and
  `payload`, the `agent_files` table with row-level security, and the third
  window in `ai_check_rate_limit`.

Limits: 30 model calls per message; 2,000 saved messages, 100 files, 64 KiB per
file and 1 MiB of files per conversation.

## Verification

- Full server suite against real PostgreSQL, new tests included.
- Pi 1.11.0 and just-bash 3.6.5, run in Node, against this server with a real
  model: it listed PRDs, read the right one, wrote a file, saved, restored the
  conversation and read the file back; a stale save was refused.
