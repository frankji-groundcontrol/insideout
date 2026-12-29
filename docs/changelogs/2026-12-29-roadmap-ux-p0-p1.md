# 2026-12-29 — Roadmap, Bookmarks & Alerts UX (Full P0 + P1)

Implemented the full P0 + P1 hardening and UX plan derived from four
adversarial UX audits and reviewed by the `backend` teammate (Codex, 8
reviewers + live browser baseline). See the
[plan](../plans/2026-12-29-roadmap-ux-p0-p1.md).

## Database & SQL (`server/db/migrations/20270108100000_roadmap_ux_p0_p1.sql`)

- Added `notify_mode` (`'none' | 'node' | 'subtree'`) to
  `insideout.roadmap_bookmarks` with column-scoped `GRANT UPDATE (notify_mode)`
  and matching `USING`/`WITH CHECK` RLS policy restricted to visible own rows.
- Added nullable `event_detail jsonb` on `insideout.notices` constrained to
  `followed_update` JSON objects (stores typed refs and scalar diffs only — no
  snapshot usernames or titles; resolved at read time under live RLS).
- Added `_merge_followed_detail(...)` and upgraded `_notice_followers()` to
  use a cycle-safe `seen[]` `UNION ALL` walk, filter `notify_mode` and view
  access before deterministic nearest-bookmark ranking, apply field-scoped
  direct-notice dedup without deleting earlier unseen diffs, merge earliest
  `from` / latest `to` on both `UPDATE` and `ON CONFLICT` paths, and keep
  explicit `EXECUTE` revokes.
- Added title-free cycle-safe `_bookmark_subtree_stats(uuid[])` for bookmark
  health lateness counts.

## Backend (`server/internal/`, `server/cmd/insideout/`)

- Added `POST /api/v1/alerts/read` (`humanOnly`) for bounded, revision-checked
  CAS bulk acknowledgement scoped to `direct` or `followed_update`, returning
  `{applied, skipped}`. Legacy unbounded `POST /api/v1/alerts/quiet/read`
  returns `400 bulk_read_scoped`; CLI usage updated (`cli_alerts.go`).
- Added `hiddenFollowedUnread` computed from the same authorized `visible` CTE
  snapshot before `LIMIT 50` in `GET /api/v1/alerts`, and stripped personal
  bookmark attribution (`viaNodeId` / `viaTitle`) on agent-token responses.
- Added `PATCH /api/v1/roadmap/{nid}/bookmark` (`humanOnly`, never upserts)
  for safe Unfollow, optional `notifyMode` on `PUT` (bare `PUT` preserves
  existing mode; defaults `'subtree'` on insert), and batched cycle-safe
  bookmark health hydration (`late`, `waitsOn`, `blocking`, `unreadCount`
  counted once per `viaNodeId`) sorted by urgency first.
- Exposed `parentWritable` on every node view matching `requireNodeManager`
  so opened child subtrees keep Move/Delete/Delegate accurate.
- Added `assignedInside` on `MyRoadmapRoot` so explicitly assigned deep nodes
  beneath unowned fallback plan-writer roots are surfaced in `My work`.
- Added real PostgreSQL tests covering notify modes, column-scoped RLS,
  `event_detail` privacy/merge/partial-dedup/CHECK, `105 → 55 → 6` hidden
  unread CAS flow, `parentWritable`, `assignedInside`, and agent attribution
  stripping.

## Frontend (`client/lib/`)

- **Theme & contrast:** distinct micro-icons and borders on `ShadeChip`
  (`warnAmber`/`lightInk` danger polarity in dark mode, preserving `DESIGN.md`
  buttons); `palette.fgBrand` for dark-mode brand text/icon labels;
  `selected` forwarding in `BlockChoice`; `>= 44px` hit areas on chips and
  mobile window controls (`roomy: true`).
- **Dashboard:** reordered `My work` above `Bookmarked`, merged & deduplicated
  by node ID with inline bookmark toggle + Undo snackbar, extracted shared
  responsive `RoadmapSummaryCard` (fixes `390px` crushed titles), fixed
  `onTapAttention` to route overdue work before `quietProject`, added
  safe-area top inset, and added optimistic rollback + SSE-coalesced refreshes
  in `BookmarksController`.
- **Roadmap:** switched card body taps to open the node window immediately
  (0ms, removing `kDoubleTapTimeout` lag), added explicit branch drill-in
  chevrons (local re-root inside embedded windows/sheets), added a pinned
  lone-root Canvas anchor (keeping header `New item` aligned with `+ Next
  step`), made cross-branch `waitsOn`/`blocking` links clickable, exposed
  bookmark + notify-mode toggle in leaf windows/pages, demoted `Remove
  bookmark` from primary to 40px secondary, dropped redundant breadcrumb
  current-node title, capped Canvas header at 40%, moved phone `CoachBubble`
  to top-right below utility icons, added delegated-lead capability hint and
  muted `Requires parent or project owner` menu label, gated `_NodeEdit`
  fetches behind `_restructure`, and preserved `?view=` across bookmark chips.
- **Alerts:** split `Messages` into `Direct messages` and `Following` with
  CAS-safe `Mark shown as read`, `hiddenFollowedUnread` banner, structured
  `eventDetail` diff formatting, inline `Stop alerts` (Unfollow) and
  `Open in roadmap`, per-row `_pending` state, square unread block, and
  background-refresh error banner.
- **Copy (EN/ZH):** aligned `At risk` / `需重点关注`, `Open workspace`,
  `Groups` / `分组`, `Blocked` / `未解锁`, `due soon` / `临期`,
  `Open section` / `进入此分支`, `已完成` parity in ZH, `from` / `继承自`,
  and clarified `rollup` and `noneScheduled` copy.
- Split `alerts_page.dart`, `roadmap_page.dart`, `roadmap_page_views.dart`,
  and `roadmap_bookmarks_test.dart` to stay well within the 350-line budget.

## Post-implementation audit fixes (`20270108110000_roadmap_ux_audit_fixes.sql`)

Resolved all 10 P1 findings and P2 cleanups from the `backend` (Codex)
post-implementation audit:

- **SQL & store:** 6-arg `_merge_followed_detail` (drops 5-arg overload,
  stores `creatorId` UUID so later edits never credit a different creator);
  same-transaction direct-notice dedup strips superseded fields from existing
  unread rows, retires empty `op='update'` rows, and suppresses `deadline` only
  on `accepted` (not `declined`); cycle-safe `UNION` helper
  `_bookmark_structural_nodes(uuid[])`; `assignedInside` `WHERE w.found IS NOT
  TRUE` fix; `validBookmarkLinksTx` / `bookmarkUnreadTx` checking active
  bookmark, `notify_mode`, current ancestry, and `created_at <= notice.created_at`;
  `ReadNoticesScoped` title-only `_inside_project` parity; `SharePage` optional
  `noticeId` guard (`FOR UPDATE`, returning `ErrNoticeChanged` / 409 if an
  `access_asked` notice was already refused concurrently); split
  `resolveNoticeDetailsTx` under the 80-line budget; updated
  `surfaceparity/omissions_test.go` and refreshed `roadmap_node_full.json` /
  `roadmap_expand_confirm.json` fixtures with `parentWritable: true`; added
  `TestAuditFixesSameTxDedupDeclinedCreatorAndStaleVia` and tightened CHECK
  assertion (`SQLSTATE 23514`, `notices_event_detail_check`).
- **API & CLI:** `int32` bounds check on `eventRev`, `*string` `notifyMode` on
  `PUT`, rejected `quiet` locally in `cli_alerts.go`, removed stale `quiet`
  docs in `docs/usage/cli-mcp-and-guidance.md` and `apiclient/roadmap_tree.go`.
- **Flutter:** shared `n.id` pending key + `noticeId` on `access_asked`
  `share`/`refuse`; 100-item chunking in `AlertsController.markReadBatch` and
  `bookmarks?.refresh()` replacing `clearUnreadLocal()`; `guardWrite` result
  check + refresh in `AlertsPage._unfollow`; `creatorName` rendering for
  `op == 'insert'`; authoritative snapshot + per-node overlay in
  `BookmarksController` preserving `_trailing` and `_reqSeq` stale-GET safety
  with `undoRemove` session/intent tokens and stable `ScaffoldMessenger`;
  Dashboard merge-before-rank (`late > blocked > unread > calm`) before slicing
  top 3 and preserved deep links on parentless bookmarked roots; separated
  `RoadmapWindowScope.tap` / `open` / `drill` with non-destructive `reroot`
  collision handling, safe failed-lookup no-op, and embedded Groups `onDeleted`
  wiring; safe `_addRoot` failure handling (no accidental second root);
  `Set<String>` parent-ID check in Progress; ZH full-width colon stripping in
  `roadmap_glance_lines.dart`; mobile `CoachBubble` clearance on Roadmap
  breadcrumbs and `MyWorkDetail`; single Bookmark button on mobile leaf pages;
  44×44 bell notify-mode hit target; updated `docs/architecture/roadmap-tree.md`
  and all stale tests (`alerts_test.dart`, `roadmap_bookmarks_test.dart`,
  `roadmap_canvas_view_test.dart`, `roadmap_view_address_test.dart`,
  `roadmap_delete_*`, `roadmap_tree_polish_test.dart`,
  `roadmap_surfaces_test.dart`, `roadmap_task_edit_test.dart`,
  `roadmap_mine_collapse_test.dart`, `my_work_page_test.dart`,
  `auth_door_privacy_link_test.dart`, `page_access_dialog_test.dart`).

## Final sign-off audit fixes (`20270108120000`–`20270108140000`)

Resolved all remaining P1 and key P2 findings from the final review:

- **Same-tx urgent request tracking & charge reconciliation
  (`20270108130000`–`20270108140000`):** `_notice_task()` records exact urgent
  notice IDs closed by a completion transition in transaction-local
  `app.closed_urgents` (independent of whether `finished` is emitted, so
  `requester = actor` is preserved too). On same-tx reopen,
  `_notice_followers()` deletes superseded `finished` notices and restores
  those exact urgent rows reconciled to current `_node_charge` (leaving
  explicit withdrawals closed and closing again if the requester is now the
  charge).
- **Per-insert subscription identity & lock order:** added immutable
  `subscription_id` on `roadmap_bookmarks` stored as `viaSubscriptionId` in
  `event_detail`; verified subscription identity (with `created_at` fallback
  for legacy pre-migration rows only) plus child/sender visibility in
  `SetBookmarkNotifyMode`, `validBookmarkLinksTx`, and `bookmarkUnreadTx`;
  moved `lockUserBookmarksTx` to the start of `EraseUser` (ahead of sole-owner
  workspace cascade deletes and notices) and ahead of `clearOwnershipTx` in
  `memberships.go`.

- **Bookmarks SSE-during-write race (P1 #1):** `BookmarksController` now
  invalidates `_reqSeq++` again on write success right before dropping the
  optimistic overlay so mid-write SSE GETs cannot resurrect a deleted bookmark
  or revert a changed mode (covered by regression test in
  `roadmap_bookmarks_test.dart`).
- **Stale alert-originated Unfollow guard (P1 #2):** `PATCH
  /api/v1/roadmap/{nid}/bookmark` accepts optional `noticeId` + `eventRev`
  verified under `FOR UPDATE OF m, b` row locks against open
  `followed_update`, `event_rev`, `viaNodeId`, `subscription_id` (falling back
  to `created_at` only for legacy pre-migration rows lacking
  `viaSubscriptionId`), `notify_mode <> 'none'`, and current ancestry (`409
  notice_changed` on mismatch); `AlertsPage._unfollow` forwards them and
  refreshes both alerts and bookmarks.
- **Same-tx done-then-reopen reconciliation (P1 #3):**
  `20270108120000_roadmap_ux_final_fixes.sql` suppresses `status` for
  `finished` only when entering `done`/`validated`, deletes superseded
  same-tx `finished` notices on reopen, and recomputes legacy `note` after
  stripping superseded fields (covered by
  `TestSameTxDoneThenReopenReconcilesFinished`).
- **Embedded `Mine` delete & P2s (P1 #4):** wired `onDeleted` on Canvas
  `RoadmapNodeMenu` for embedded `Mine`; registered `store.ErrNoticeChanged`
  as HTTP `409 notice_changed` in `store_error.go`; guarded empty
  unknown-length `PUT` EOF decoding in `api/roadmap_bookmarks.go`; routed
  `Open in roadmap` through the revision-checked `_open` path; kept
  multi-editor insert+diff phrasing neutral; made `_resolve` lazy; replaced
  quadratic `loneRootOf` / descendant counts with O(n) helpers; cleared
  `_myWorkIds` on `My work` load failure; surfaced Undo snackbar errors;
  updated `docs/architecture/alerts.md` and tightened SQLSTATE/HTTP 409 tests.
