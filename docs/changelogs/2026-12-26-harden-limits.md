# 2026-12-26 — Hardening the limits

- **Alerts** arrive within ten seconds, not a minute, while the app is in view.
- **Email** when an urgent request or a request for access lies unread for ten minutes: at most one an
  hour, numbers and a link only, with a switch in the profile
  ([how](../architecture/alerts.md#by-email)). Only on servers with `INSIDEOUT_MAIL_API_KEY`.
- **`scripts/service.sh`** keeps the app running on a Mac from sign-in
  ([usage](../usage/local-development.md)).
- **The coach on a plan** says what the plan has when the person says otherwise, never offers to
  contact somebody else, and names every task as the plan does (in code). `eval/plan.mjs` measures it:
  14 questions with known answers.
- **Fixed: a loop of tasks** made a move run until the statement timeout, since
  `20270104100000_notices_follow.sql`. The suite that should have caught it had reused a cached result.
- The license notices name the libraries that came with `mcp-go` 1.9.
- "Needs attention" fits on a 360 px phone.

Run `insideout migrate` (`20270105100000_alert_mail.sql`, `20270105110000_loops_end.sql`) before the
new server. `GET` and `PATCH /me` gain `mailAlerts`.

Verified: the full Go suite, uncached, on real PostgreSQL; all Flutter and worker tests; every main
page and the coach with the real model in Firefox 162 (1500 and 500 px, its narrowest), no console
errors. The coach answered 34 of 36 questions right before the change; after it, 42 of 42 had the facts right
but two gave a task a translated name, which the code now prevents, and a last round had 14 of 14. The
updated GitHub Actions were checked against their `action.yml` and with `actionlint`, not run: CI is off,
and `release.yml` publishes nothing without a green CI run.

Not done: the coach in the phone apps, which cannot be built on a machine without Xcode or the Android
SDK. The web app in the phone's browser has it.
