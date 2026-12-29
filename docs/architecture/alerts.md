# Alerts and the bell

What waits for one person, across their workspaces (2026-12-26). Two loudness levels, on purpose:

| | What | When it goes |
| --- | --- | --- |
| **Urgent** | An urgent request about a task they are in charge of; their own late tasks, as one alert | Greets them at every login and reopening until "Mark as read". Read is not done: the request stays in the bell until the task is finished. Late work is back the next day while any is late |
| **Quiet** (the bell) | Dates that wait for their word; work handed to them or back; answers to dates they suggested; an urgent request of theirs that is finished; access asked for, given or refused; a PRD that asks for review; what became of their own PRD; what happened to their place in a workspace; updates inside a bookmarked subtree (`followed_update`) | A date: once it is answered. The rest: once read |

## Urgent requests

- Anyone who can see a task may ask the person in charge of it (owner, else the nearest above, else
  the project's owner), with a reason.
- One open request per task and sender, five a day, withdrawn ones included (`UrgentPerDay`).
- The sender sees whether it was read, and may withdraw it.
- Finishing the task closes it and tells the sender. When someone else comes to be in charge (the
  task or one above it changes hands or moves, or the project gets a new owner), the request goes
  to them, unread again.

## Access

Whoever meets a closed page can ask for it. The answer is the same whether or not the page
exists. The question goes to who is in charge of it, else to the workspace's owner. Opening the page
to the asker answers it and tells them; so does **Not now** (`access_refused`, which carries no title).

A request stays open until it is answered, or for seven days; until then a second one changes nothing.
`asked` lists the pages the reader has an open request for, so the page still says so after a reload.
Only a member's request is stored. Someone outside the workspace gets the same 202 and is told on
the page what to do instead: ask for the workspace's code. The text is the same whether or not the page exists.

## Reviews

A PRD that goes to `reviewing` tells each admin of its workspace who can open it, except whoever sent it.
Once its status changes again, the message leaves everybody's bell.

`approved` and `rejected` tell the author (`review_approved`, `review_rejected`), unless they decided
themselves. That message closes at the next status change too. The note of a
rejection is its reason (`prds.review_note`, `20270106100000_prd_life.sql`).

## Somebody's place in a workspace

| Kind | Who hears it |
| --- | --- |
| `made_admin`, `made_member` | The person whose role changed |
| `workspace_given` | The new owner, also when the old one deleted their account |
| `removed` | The person who was removed |
| `workspace_deleted` | Everyone who was in it |

- Triggers on `workspace_memberships` and `workspaces` write them (`20270106120000_membership_notices.sql`).
  What people did themselves, leaving included, is not told to them.
- They carry the workspace's name as it was (`workspace_title`) and who did it, nothing else from inside.
  `page` is `{kind: "workspace", id, title}`. For `removed` and `workspace_deleted` the row has no
  `workspace_id`: it outlives the workspace, passes the read policy for its one reader, and has `id` `""`,
  so nothing links there. The other three go out of sight with the membership.
- A newer word on the role replaces the older ones; whoever goes loses them.
- The reader may share no workspace with the sender any more, so `_notice_sender()` gives the name, for
  these messages only; `from` is `""` when that account was deleted.
- No email is sent about them.

## How it works

- `insideout.notices` (`server/db/migrations/20270103100000_notices.sql`): one row per message to one
  person, about one page or one workspace. Triggers on `roadmap_nodes` and `page_grants` write the quiet ones, so
  every way to finish, hand over or share counts. The history row of a handover puts its note on the
  message and calls a hand-back that (`20270105150000_notice_answers.sql`). A trigger on `prds` writes those about reviews
  (`20270105160000_notice_review_outcome.sql`). The app role inserts only urgent requests and
  updates only `read_at` and `closed_at`.
- Late tasks and dates to answer are not stored: they are read from `ListDeadlines` and cannot go
  stale. `users.overdue_read_at` says when late work was last read; the day turns in each task's
  workspace time zone.
- `followed_update` rows are maintained by `roadmap_nodes_notice_followers` (`_notice_followers()`,
  `20270107100000`–`20270107130000`): cycle-safe `UNION` ancestor walk, checks view access to both the
  bookmarked node and the changed node, skips the acting user and direct notices created in the same
  transaction, updates unread rows in place (backed by partial unique index
  `notices_one_unread_followed_update`) while incrementing `event_rev`, and is capped separately at
  50 rows so neither `urgent` nor direct quiet notices can be displaced
  (`server/internal/store/notices.go`). Clients pass `?rev=` when reading a notice; `409 notice_changed`
  or `404` refreshes cleanly without swallowing a newer unread update (`AlertsPage`).
- A message about a page the reader can no longer open is left out.

| Route | Effect |
| --- | --- |
| `GET /api/v1/alerts` | `{urgent, late, lateRead, answers, quiet, sent, asked}` |
| `POST /api/v1/alerts/{id}/read` | One message; `late` until tomorrow; `quiet` all of the bell. Never an agent token |
| `POST /api/v1/alerts/{id}/refuse` | "Not now" to a request for access made to the caller; 404 for any other. Never an agent token |
| `POST`, `DELETE /api/v1/roadmap/{nid}/urgent` | Ask with `{reason}`; withdraw (a person only) |
| `POST …/access/ask` on `/projects/{id}`, `/prds/{id}`, `/roadmap/{id}` | Ask to open the page, `{note}`; always 202. Never an agent token |

Store `server/internal/store/notices.go`, routes `server/internal/api/alerts.go`. CLI `alerts`, `alerts read`,
`roadmap urgent`; MCP `alerts`, `roadmap_urgent`.

## By email

A person who is not in the app gets an email when an urgent request or a request for access has lain
unread for ten minutes: `RunAlertMail` (`server/internal/api/alert_mail.go`) looks once a minute, and
`_take_alert_mail()` decides. At most one email an hour for each person, only about pages they can
still open, once per message, and again after the hour when sending failed. It holds numbers and a
link, no titles or names: nothing in the app proves that an address belongs to its account. `mailAlerts`
on `PATCH /me` (the profile page, `insideout profile update --mail-alerts off`) switches it off.
Without `INSIDEOUT_MAIL_API_KEY` nothing is taken or sent.

## On the web

`client/lib/session/alerts.dart` reads the alerts at sign-in, every ten seconds while the app is in view
and on coming back to it. Nothing is pushed: a live connection in each tab would use up the six that
a browser allows on plain HTTP ([BUG-031](../issues/2026-11-22-bug-031-node-window-loaded-forever.md)). `client/lib/features/alerts/alerts_host.dart` wraps every page: the full
screen at login, at reopening and after half an hour away, else the bar. The bell's page is
`alerts_page.dart`; asking for a closed page is `client/lib/features/access/ask_access.dart`.

- An alert about a task opens its details over the page, `/alerts?task=<id>`.
- A task handed over with a date to agree counts once in the bell.
- My Work and Deadlines read themselves again when the alerts change (`FollowsAlerts`), but not under
  an open dialog.
- A first read that fails shows the error and Retry, never "Nothing waits for you".
