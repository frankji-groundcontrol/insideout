# Roadmap, Bookmarks & Alerts UX — Full P0 + P1

Date: 2026-12-29
Status: Finished — all review fixes applied through migration `20270108140000_roadmap_ux_urgent_tx_track.sql`, tested across Go (DB/RLS/API/linebudget/surfaceparity) & Flutter suites, rebuilt & restarted on `0.0.0.0`.

## Context & Goal

Four adversarial UX audits (First-Time User, Multi-Hat Founder, Delegated Lead,
and Design Craft) evaluated the node-as-tree, bookmarks, subtree alerts,
Dashboard, Roadmap, and Alerts flows shipped in PR #85 (`1cae9bfa`). The owner
approved **full P0 + P1** and chose to **keep** the seeded sample tree in
`Onboarding Revamp`.

This plan incorporates every finding from the `backend` (Codex) engineering
audit against `1cae9bfa`, keeping speculative P2 scope out (no cross-project
org overview, `Cmd+K` palette, drag-reorder/`pinned` schema, persistent
multi-window state across routes, or append-only `notice_events` table).

*(The four adversarial UX critiques were generated during this session by
read-only research subagents — external to the committed repo.)*

## Engineering Review (Locked Decisions)

Audited by `backend` (8 Codex reviewers + live signed-in browser baseline on
`1360×900` and `390×844`, light/dark, EN/ZH):

1. **Event metadata privacy (`event_detail jsonb`):**
   - Store **typed references and scalar diffs ONLY** — never usernames or
     snapshot `parentTitle` / `viaTitle` strings (avoids erased third-party
     user PII surviving in someone else's alert).
   - Resolve owner usernames (`COALESCE(u.username, '')`), `parentTitle`, and
     `viaTitle` **at read time** under current access and tombstone rules;
     suppress stale/revoked source IDs, labels, and actions.
   - Strip personal bookmark attribution (`viaNodeId`/`viaTitle`) on
     agent-token `GET /api/v1/alerts` responses (`agentOK`, while bookmarks are
     `humanOnly`).
   - Add `CHECK (event_detail IS NULL OR (kind = 'followed_update' AND jsonb_typeof(event_detail) = 'object'))`
     so urgent `INSERT` callers cannot inject arbitrary `event_detail`.
2. **Cycle-safe `_notice_followers()` & partial direct-notice dedup:**
   - Append migration after `20270107130000_notice_revisions.sql`, preserving
     `SECURITY DEFINER`, `SET search_path = insideout, pg_temp`, explicit
     `EXECUTE` revokes, direct trigger running first, self-skip, both view
     checks (`b.node_id` and `NEW.id`), stable row ID, and `event_rev` increment.
   - Track visited IDs (`seen uuid[]`) + `depth` in recursive `UNION ALL`
     (plain `UNION` with depth breaks cycle termination).
   - Filter `notify_mode` (`'node'` only at `depth = 0`, `'subtree'` at
     `depth >= 0`, `'none'` excluded) and view access **before** deterministic
     nearest ranking (`ORDER BY depth ASC, node_id ASC`).
   - Dedup **covered fields only** when a direct notice fires in the same
     transaction (do NOT delete an entire unread `followed_update` row carrying
     an earlier unseen change).
   - Merge earliest `from` / latest `to` against the locked row on both
     `UPDATE` and `ON CONFLICT DO UPDATE` paths, keeping legacy `note` updated
     and dropping a field when `from == to` (preserving reversal semantics in
     `roadmap_bookmarks_test.go`).
3. **Safe CAS bulk alert read (`POST /api/v1/alerts/read`):**
   - Do **not** repurpose `/alerts/quiet/read` (old servers would silently mark
     ALL quiet rows read). Add a **distinct** `POST /api/v1/alerts/read`
     (`humanOnly` in `agentRoutePolicy` and `agent_scope_routes_test.go`)
     accepting `{kind: "direct" | "followed_update", items: [{id, eventRev}]}`
     (bounded max 100, unique positive `eventRev`).
   - Atomically match recipient, current visibility, open/unread status,
     `event_rev`, and requested kind (`direct` excludes `urgent` and
     `followed_update`). Return `{applied, skipped}`.
   - Reject unsafe legacy `POST /api/v1/alerts/quiet/read` with `400` upgrade
     guidance (covered by HTTP test in `server/internal/api/roadmap_ux_p0_p1_test.go`),
     keeping `Store.ReadQuietNotices` for internal store tests. CLI rejects
     `quiet` locally (`cli_alerts.go`).
   - Compute `hiddenFollowedUnread` from the **same** authorized `visible` CTE
     snapshot **before** `LIMIT 50` and include it in `GET /api/v1/alerts` and
     the bell badge.
4. **Bookmark `notify_mode` + column-scoped `UPDATE`:**
   - Add `notify_mode text NOT NULL DEFAULT 'subtree' CHECK (notify_mode IN ('none', 'node', 'subtree'))`.
   - Column-scoped `GRANT UPDATE (notify_mode) ON insideout.roadmap_bookmarks TO insideout_app;`
     with `FOR UPDATE` RLS policy matching `USING` and `WITH CHECK`:
     `user_id = insideout.current_user_id() AND insideout._page_level('task', node_id, insideout.current_user_id()) >= 1`.
   - Bare `PUT /api/v1/roadmap/{nid}/bookmark`: defaults to `'subtree'` on new
     row; preserves existing mode on repeated bare `PUT`. Explicit
     `{"notifyMode": "none"|"node"|"subtree"}` sets that mode.
   - New `PATCH /api/v1/roadmap/{nid}/bookmark` (`humanOnly`) updates **only**
     an existing visible row (404 if gone; used by Alerts **Unfollow** so it
     never recreates a deleted bookmark).
   - Preserve `_remove_bookmark` after revocation and shared `lockUserBookmarksTx`.
   - Add app-role RLS tests covering own/peer/revoked/actorless, immutable
     columns, invalid mode, member removal, erasure, and concurrent writes.
5. **Bookmark health hydration, `assignedInside`, & `parentWritable`:**
   - Batched, cycle-safe `(root, id)` membership query with `seen` array for
     bookmark health (`late`, `waitsOn`, `blocking`, `unreadCount`); dependency
     metadata remains visibility-gated (`_waits_on` / `_waited_by`).
   - Count each unread `followed_update` once against its `viaNodeId` (when
     still valid & visible; ignore stale/removed attributions).
   - `late` counts unfinished leaves overdue in workspace timezone, matching
     `MyWork`.
   - `assignedInside` on `MyRoadmapRoot`: only explicitly assigned nodes
     (`owner_user_id = $2`) beneath a fallback unowned plan-writer root (not
     under an intermediate explicitly owned node).
   - `parentWritable`: exact parity with `requireNodeManager` (Edit on
     `parent_id` if present, or Edit on `project_id` if root) — distinct from
     `_can_write_under`.
6. **Dashboard merge, ordering & SSE coalescing:**
   - Merge `My work` roots and bookmarks by `node.id` **before** ranking and
     limiting previews (never lose a 4th bookmarked root, its `notifyMode`,
     `unreadCount`, `assignedInside`, or deep link).
   - Reorder `My work` above `Bookmarked`, define deterministic priority
     (overdue > blocked > unread > calm), keep `unreadCount` distinct from
     `late`, and fix `onTapAttention` to route overdue work before
     `quietProject`.
   - Coalesce bookmark refreshes on roadmap SSE (one in-flight + one trailing)
     and invalidate unread counts explicitly after alert marks.
7. **Consistent click model & lone-root Canvas anchor:**
   - Explicitly reverse PR #85's branch-drills-on-body rule:
     - **Single click on card body** opens the node window/sheet immediately
       (0ms — remove `kDoubleTapTimeout` stall) for both leaves and branches.
     - **Explicit `Open tree` / chevron button** drills into the subtree on the
       page.
     - **Inside an embedded window/sheet**, clicking a branch chevron/menu
       re-roots **locally** inside that window (preserving neighboring windows
       and guarding self/already-open re-root; fetch on demand if not in local
       subtree, never routing away on failed lookup).
   - Expose personal Bookmark/Notify controls on leaf windows independently of
     `canWrite`.
   - Use one shared layer calculation for lone-root Canvas anchor, header
     `New item`, and Canvas `+ Next step` (keeping anchor out of the dependency
     graph while keeping deliberate top-level creation reachable).
   - Keep `view=bands` deep links working (rename user-facing label only).
8. **Design law (`DESIGN.md`) & file-budget discipline:**
   - Preserve Cobalt-Neo one-hue decree and `Cobalt.lightInk` border on
     primary/danger buttons (pinned by `block_button_test.dart`).
   - Differentiate `ShadeTone` chips with leading micro-icons + border/fill
     contrast inside Cobalt-Neo (note: `ShadeTone` has no `info` value; use
     `locked`, `pending`, `progress`, `done`, `neutral`, `danger`), keeping
     4.5:1 text contrast pinned by `cobalt_test.dart`.
   - Use `palette.fgBrand` for dark-mode brand text/icon labels.
   - Split `roadmap_page.dart` and `alerts_page.dart` (both 347/350) cleanly
     before adding code.
   - Note: `expandWaiting` already matches between `en_roadmap.dart` and
     `zh_roadmap.dart`. Align `zh_roadmap.dart` `done` with `zh_alerts.dart`.

## Checklist

- [x] Complete teammate (`backend`) engineering audit and fold in all findings.
- [x] Track 1: Write & apply migration `20270108100000_roadmap_ux_p0_p1.sql` (`notify_mode`, column-scoped `UPDATE` + RLS, `event_detail jsonb` + CHECK, cycle-safe partial-dedup merge trigger, `REVOKE EXECUTE`).
- [x] Track 2: Go store, API & CLI (`POST /api/v1/alerts/read` CAS + `hiddenFollowedUnread` + agent attribution strip, bookmark `notifyMode` + `PATCH` + cycle-safe health hydration + urgency sort, `parentWritable`, `assignedInside`, `cli_alerts.go`, `agent_scope.go` + tests + real Postgres RLS tests).
- [x] Track 3: Flutter theme, tokens & accessibility (`ShadeChip` micro-icons + contrast, `fgBrand` dark accents, `BlockChoice` `selected`, >=44px hit targets, mobile `RoadmapWindowFrame` `roomy: true`).
- [x] Track 4a: Split `alerts_page.dart` + split `roadmap_page.dart` (stay well under 350 lines).
- [x] Track 4b: Dashboard unified `RoadmapSummaryCard`, merge-before-rank, reorder (`My work` above `Bookmarked`), `onTapAttention` fix, optimistic bookmark overlay + Undo.
- [x] Track 4c: Roadmap 0ms window click + branch chevron/local re-root + lone-root Canvas anchor + clickable deps + leaf/root bookmark + header de-dup + mobile `CoachBubble` + delegated-lead strip + server `parentWritable` + gated `_NodeEdit` fetches + SSE coalescing.
- [x] Track 4d: Alerts Direct vs Following split + CAS bulk read + `hiddenFollowedUnread` banner + structured `eventDetail` rendering + inline Unfollow + EN/ZH plain-language copy pass.
- [x] Verify: DB-gated Go tests, line budget, `flutter analyze`, Flutter tests (updating click tests for 0ms window), redaction check, rebuild & restart live `0.0.0.0` stack, live browser-use visual check (desktop + `390×844` mobile).
- [x] Update `docs/architecture/{roadmap-tree,alerts}.md`, changelog, indexes, and close plan.
