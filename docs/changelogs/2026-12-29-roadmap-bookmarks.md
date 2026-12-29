# 2026-12-29 — Roadmap bookmarks, subtree alerts, and branch-first navigation

## Summary

Implemented the user-requested hierarchical node-bookmark workflow so people
who wear multiple hats (or follow work outside their own branch) can pin any
visible roadmap node as a shortcut and receive bell updates across its subtree:

1. **Database & RLS (`server/db/migrations/20270107100000_roadmap_bookmarks.sql`):**
   - Added `insideout.roadmap_bookmarks(user_id, node_id, created_at)` with
     `FORCE ROW LEVEL SECURITY` (`SELECT` and `INSERT` require
     `_page_level('task', node_id, current_user_id()) >= 1`; `DELETE` lets users
     remove their own rows).
   - Extended `notices_kind_check` with `followed_update`.
   - Added trigger `roadmap_nodes_notice_followers` (`_notice_followers()`)
     firing after `INSERT` or `UPDATE OF status, owner_user_id, deadline`. It
     notifies followers of the node or any ancestor, skips the acting user and
     anyone who already received a direct notice on that node in the same
     transaction, checks `_page_level >= 1`, deduplicates across ancestors, and
     collapses unread `followed_update` rows per `(user_id, node_id)`.
2. **Go store & API (`humanOnly`):**
   - Added `server/internal/store/roadmap_bookmarks.go` (`ListBookmarks`,
     `AddBookmark`, `RemoveBookmark`).
   - Added `server/internal/api/roadmap_bookmarks.go` (`GET /api/v1/bookmarks`,
     `PUT /api/v1/roadmap/{nid}/bookmark`,
     `DELETE /api/v1/roadmap/{nid}/bookmark`), registered in `server.go`, and
     classified all three as `humanOnly` in `agentRoutePolicy`.
3. **Flutter client:**
   - Added `models_bookmark.dart`, `requests_bookmarks.dart`,
     `client_bookmarks.dart`, and `session/bookmarks.dart` (`BookmarksController`,
     provided in `main.dart`).
   - Added `BookmarksSection` on the Dashboard (`home_field.dart` /
     `dashboard_page.dart`), `RoadmapBookmarksBar` + `RoadmapBookmarkButton`
     in the Roadmap header, Bookmark / Remove bookmark and **Open in window**
     items in `RoadmapNodeMenu`, and bilingual `en`/`zh` strings for bookmarks
     and `followed_update` alert details.
   - Updated branch card taps (`inside > 0` / `descendants > 0`) in
     `RoadmapStepBox` and `RoadmapNodeCard` to drill straight into their
     subtree (`/projects/:id/roadmap/:nodeId`); leaf taps still open their
     detail window/sheet, and **Open in window** keeps floating windows
     available for branches too.

## Hardening pass (after `backend` 8-subagent audit)

Addressed all 7 P1 and 13 P2 findings from the read-only audit:

- **Migration `20270107110000_roadmap_bookmarks_hardening.sql`:**
  - Cycle safety: `_notice_followers()` uses `UNION`; `_node_path()` tracks visited ids (`seen`).
  - Hidden ancestor bookmarks stop emitting alerts (checks `_page_level` on both `b.node_id` and `NEW.id`, deduplicating recipients first).
  - Multi-statement direct-notice dedup separates stale follower cleanup from insertion eligibility.
  - Updates existing unread `followed_update` rows **in place** to keep alert UUIDs stable across edits.
  - Added actor-bound `SECURITY DEFINER` helpers `_remove_bookmark(uuid)`, `_purge_my_bookmarks()`, and `_clear_member_bookmarks(uuid, uuid)` so revocation, erasure, and workspace removal never leave dormant rows.
  - Explicitly revoked `EXECUTE` on `_notice_followers()` from both `PUBLIC` and `insideout_app`.
- **Go store & API:**
  - `notices.go` fetches open `urgent` rows independently of the quiet `LIMIT 100` so follower traffic can never displace urgent alerts or login greetings.
  - `roadmap_bookmarks.go` hydrates bookmarks tolerating concurrent deletion/revocation, gates `INSERT` atomically, and removes via `_remove_bookmark`.
  - `erasure.go` calls `_purge_my_bookmarks()`; `memberships.go` calls `_clear_member_bookmarks`.
  - Shared `corsAllowedMethods` (with `PUT`) between `cors.go` and `middleware.go` dev CORS.
  - Registered all 3 bookmark routes in `agent_scope_routes_test.go` (`humanOnlyRoutes`) and `roadmap_bookmarks` in `rls_walk_test.go` (`rlsTables` + seeded row).
- **Flutter client:**
  - `models_bookmark.dart` always includes `nodeId` in shortcut paths so multiple parentless root goals stay distinct.
  - `BookmarksController` uses request/session generations, per-node pending guards, explicit `add`/`remove`, error tracking, and app-resume refresh.
  - `DashboardPage` refreshes bookmarks on entry and manual refresh; `BookmarksSection` bounds preview to 3 items with retry banner and explicit `remove`.
  - `RoadmapBookmarkButton` disables and `RoadmapNodeMenu` hides bookmark actions until loaded, both capture explicit `add`/`remove` intent, and `RoadmapNodeMenu` hides `Open in window` on `openedRoot`.
  - `RoadmapHeader` wraps controls and actions cleanly for 320px embedded windows; `RoadmapProgressView` shares branch-drill-in behavior with Canvas and Bands; `AlertsPage` handles superseded 404 alert reads gracefully.

## Verification

- Migrations `20270107100000_roadmap_bookmarks.sql`, `20270107110000_roadmap_bookmarks_hardening.sql`, `20270107120000_roadmap_bookmarks_polish.sql`, and `20270107130000_notice_revisions.sql` applied to local PostgreSQL.
- Go store tests (real PostgreSQL, owner pool for raw bookmark counts with positive preconditions): `TestRLSWalk`, `TestRLSWriteWalk_NoRowChanges`, `TestRoadmapBookmarksAndSubtreeAlerts` (incl. `event_rev` stale-read refusal & cross-user delete isolation), `TestUrgentAlertNotDisplacedByFollowedUpdates` (105 updates preserving both `urgent` and direct `assigned` notices), `TestBookmarksAndFollowerTriggerHandleParentCycle`, and `TestConcurrentBookmarkAddWaitsForMemberRemoval` (two-connection lock test) — all PASS.
- Go API tests: `TestBookmarkHTTPRoundTripAndAuthz` (real store `200`/`204`/`400`/`401`/`404`), `TestEveryRouteHasAnAgentScopeDecision`, `TestAgentRoutePolicyCoversEveryRoute`, `TestAgentTokenOpensOnlyTheAgentRoutes`, `TestEveryRouteRequiresAuthUnlessPublic`, and `TestDevCORSPreflightAllowsPUT` — all PASS.
- Go line budget: `go test ./internal/linebudget` — PASS.
- Flutter: `flutter analyze --no-fatal-infos` — 0 errors, 0 warnings (8 pre-existing `info` lints in `lib/api/`); 94/94 tests passed (`line_budget_test.dart`, `roadmap_bookmarks_test.dart`, window/tree tests, `dashboard/`, and `alerts/`).
- `./scripts/check-redaction.sh` — 0 findings.
