# BUG-032 — A reader and a workspace admin both got HTTP 500 on a PRD commit

**Fixed 2026-12-26** in the [PRD API changes](../changelogs/2026-12-26-prd-api-fixes.md).

On a teammate's draft, a valid `POST /prds/{id}/commit` failed in two ways.

- A reader could open the PRD, but the update policy hid it from the locking
  query. The store passed through the database's empty result. It now checks
  view access and returns 403 to a reader or 404 when the PRD is hidden.
- A workspace admin could commit, but the author-only snapshot policy rejected
  the required revision. The store now inserts the commit first in the same
  transaction. The [migration](../../server/db/migrations/20270105120000_prd_admin_commit.sql)
  permits only a matching revision by that admin.

The [API regression](../../server/internal/api/prd_journeys_test.go) checks the
reader and outsider responses, unchanged history after refusals and successful
admin commits. The [PostgreSQL test](../../server/internal/store/prd_commit_lock_test.go)
also verifies that an admin cannot insert a standalone revision directly,
even with a note that looks like a commit.
