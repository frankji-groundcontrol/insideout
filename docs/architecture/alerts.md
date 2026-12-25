# Alerts and the bell

What waits for one person, across their workspaces (2026-12-26). Two loudness levels, on purpose:

| | What | When it goes |
| --- | --- | --- |
| **Urgent** | An urgent request about a task they are in charge of; their own late tasks, as one alert | Greets them at every login and reopening until "Mark as read". Read is not done: the request stays in the bell until the task is finished. Late work is back the next day while any is late |
| **Quiet** (the bell) | Dates that wait for their word; work handed to them or back; answers to dates they suggested; an urgent request of theirs that is finished; access asked for or given | A date: once it is answered. The rest: once read |

## Urgent requests

- Anyone who can see a task may ask the person in charge of it (owner, else the nearest above, else
  the project's owner), with a reason.
- One open request per task and sender, five a day, withdrawn ones included (`UrgentPerDay`).
- The sender sees whether it was read, and may withdraw it.
- Finishing the task closes it and tells the sender. When the task changes hands, the request goes
  to the new person in charge, unread again.

## Access

Whoever meets a closed page can ask for it. The answer is the same whether or not the page
exists. The question goes to who is in charge of it, else to the workspace's owner; opening the page
to the asker answers it and tells them.

## How it works

- `insideout.notices` (`server/db/migrations/20270103100000_notices.sql`): one row per message to one
  person, about one page. Triggers on `roadmap_nodes` and `page_grants` write the quiet ones, so
  every way to finish, hand over or share counts. The app role inserts only urgent requests and
  updates only `read_at` and `closed_at`.
- Late tasks and dates to answer are not stored: they are read from `ListDeadlines` and cannot go
  stale. `users.overdue_read_at` says when late work was last read; the day turns in each task's
  workspace time zone.
- A message about a page the reader can no longer open is left out.
- Known limit: a task moved under another one, or a project with a new owner, keeps an open
  request with the person it was sent to.

| Route | Effect |
| --- | --- |
| `GET /api/v1/alerts` | `{urgent, late, lateRead, answers, quiet, sent}` |
| `POST /api/v1/alerts/{id}/read` | One message; `late` until tomorrow; `quiet` all of the bell. Never an agent token |
| `POST`, `DELETE /api/v1/roadmap/{nid}/urgent` | Ask with `{reason}`; withdraw (a person only) |
| `POST …/access/ask` on `/projects/{id}`, `/prds/{id}`, `/roadmap/{id}` | Ask to open the page, `{note}`; always 202. Never an agent token |

Store `server/internal/store/notices.go`, routes `server/internal/api/alerts.go`. CLI `alerts`, `alerts read`,
`roadmap urgent`; MCP `alerts`, `roadmap_urgent`.

## On the web

`client/lib/session/alerts.dart` reads the alerts at sign-in, every minute and on coming back to the
app: nothing is pushed. `client/lib/features/alerts/alerts_host.dart` wraps every page: the full
screen at login, at reopening and after half an hour away, else the bar. The bell's page is
`alerts_page.dart`; asking for a closed page is `client/lib/features/access/ask_access.dart`.
