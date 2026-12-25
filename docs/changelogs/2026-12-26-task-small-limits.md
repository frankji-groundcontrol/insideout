# 2026-12-26 — Tasks: the smaller limits

- **Any time zone.** The web offers every zone, with a search, not only the one of the device. A
  workspace still in UTC shows the choice on its own page to an admin who is elsewhere.
- **Steps keep their PRD section.** Breaking down a linked task links the steps too, and the
  Progress view shows the PRD mark.
- **Who waits on you.** A hidden task that waits on yours now shows as "Restricted task" with its
  owner's name. It was left out before, so someone could hold up a colleague unknowingly.
- **Deadlines.** By date, a task that waits for your answer is listed once, on top. The details name
  the person in charge when the task takes them from the task above.
- **Faster lists.** My Work and Deadlines first narrow to the reader's projects
  (`20270102100000_waited_by.sql`; run `insideout migrate` before the new server). With 39,000 tasks in the
  test database, Deadlines went from about 500 ms to 60, My Work from 255 to 46.

## Verified

Go tests on real PostgreSQL, Flutter tests, and Chromium against the real server: a zone found and
set, the mark on Progress, a restricted task named under "Blocking".
