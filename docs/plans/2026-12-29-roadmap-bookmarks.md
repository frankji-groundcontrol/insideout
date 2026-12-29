# Roadmap bookmarks & branch-first navigation

Date: 2026-12-29
Status: Finished

## Goal

Support hierarchical, self-contained node trees and multi-role users:

1. **Bookmarks on both Dashboard and Roadmap header** — personal pointers to
   any visible roadmap node (shortcut + rollup progress + deadline pressure),
   independent of ownership/permissions.
2. **Subtree alerts for bookmarked nodes** — bookmarking a node subscribes the
   user to `followed_update` quiet bell notifications for changes in that node
   and its descendants (new sub-task, status change, owner change, deadline
   change), excluding self-edits and already-delivered direct notices.
3. **Branch-first navigation** — clicking a branch card (`inside > 0` /
   `descendants > 0`) opens straight into its subtree (`/projects/:id/roadmap/:nodeId`);
   leaf cards still open their detail window/sheet. **Open as tree**, **Details**,
   **Edit**, and **Bookmark / Remove bookmark** stay accessible in the node menu and
   subtree header.

## Engineering review

- **Minimal schema:** single `insideout.roadmap_bookmarks(user_id, node_id, created_at)`
  table with `FORCE ROW LEVEL SECURITY`. Visibility and insert require
  `insideout._page_level('task', node_id, user_id) >= 1`; delete allows the
  owner to clean up their own row anytime.
- **No permission bleed:** bookmarks never grant view/edit/manage rights. If a
  node becomes restricted or deleted, it disappears from `GET /bookmarks` and
  stops sending alerts automatically.
- **Alert noise control:** trigger `_notice_followers()` fires on `INSERT` and
  relevant `UPDATE`s (`status`, `owner_user_id`, `deadline`) on
  `insideout.roadmap_nodes`. It deduplicates users across ancestors (`SELECT DISTINCT`),
  skips `current_user_id()`, skips anyone who already received a direct notice
  on the same node in the same transaction, and collapses unread
  `followed_update` rows per `(user_id, node_id)`.
- **Agent scope:** bookmark routes are `humanOnly` in `agentRoutePolicy`
  (personal choices, matching `alerts/read` and `access`).
- **Modular client code:** new small files (`client/lib/api/models_bookmark.dart`,
  `client/lib/api/client_bookmarks.dart`, `client/lib/api/requests_bookmarks.dart`,
  `client/lib/session/bookmarks.dart`,
  `client/lib/features/dashboard/bookmarks_section.dart`,
  `client/lib/features/project/roadmap_bookmarks_bar.dart`) keep every file
  within the 350-line file budget (`client/test/line_budget_test.dart`). Note:
  `client/test/line_budget_test.dart` checks file length only; `roadmap_header.dart`
  was split into `_buildWindowed` and `_buildPage` to stay under the 80-line
  function guidance, while `_act()` in `roadmap_node_menu.dart` is 86 lines.
- **Real DB tests:** migrations `20270107100000_roadmap_bookmarks.sql`,
  `20270107110000_roadmap_bookmarks_hardening.sql`, and
  `20270107120000_roadmap_bookmarks_polish.sql` applied to local Postgres and
  covered by `DATABASE_URL`-gated Go tests (`roadmap_bookmarks_test.go`,
  `rls_walk_test.go`, `rls_write_walk_test.go`).

## Checklist

- [x] Inspect existing plans, alerts, roadmap, dashboard, and agent route policy.
- [x] Write migrations `20270107100000_roadmap_bookmarks.sql`, `20270107110000_roadmap_bookmarks_hardening.sql`, and `20270107120000_roadmap_bookmarks_polish.sql`.
- [x] Add Go store (`roadmap_bookmarks.go`), API (`roadmap_bookmarks.go`), route registration, CORS `PUT` parity, and `agentRoutePolicy` entries.
- [x] Add Go DB-gated store tests + API CORS/authz tests (`agent_scope_routes_test.go`, `rls_walk_test.go`).
- [x] Add Flutter models, API client, `BookmarksController`, bilingual `en`/`zh` strings.
- [x] Add Dashboard `BookmarksSection`, Roadmap `RoadmapBookmarksBar` + header bookmark toggle, node menu bookmark toggle, and alert bell formatting for `followed_update`.
- [x] Update branch card tap in `RoadmapStepBox`, `RoadmapNodeCard`, and `RoadmapProgressView` to drill straight into subtree while preserving leaf tap and menu actions (**Open in window** added for non-`openedRoot` nodes).
- [x] Add Flutter widget/unit tests covering bookmarks, dispose safety, alert text, and branch-click navigation; updated 5 window/tree test files to match the new branch-click behavior.
- [x] Run migrations, targeted `go test` (with `DATABASE_URL`), `flutter analyze`, targeted `flutter test` suite (92 tests), and redaction check.
- [x] Rebuild/serve web & restart Go API on `0.0.0.0` (with current dev setup) and verify live (`healthz=200`, `unauth_bookmarks=401`, `cors_put=204`, `web=200`).
- [x] Update `docs/architecture/roadmap-tree.md`, `docs/architecture/alerts.md`, changelog, and indexes; mark plan Finished.
