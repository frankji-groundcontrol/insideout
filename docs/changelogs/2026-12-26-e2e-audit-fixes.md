# 2026-12-26 — E2E audit fixes across workspaces, PRD history, export and roadmaps

Follow-up fixes from the live `browser-use` E2E audit
([report](../design-qa/2026-12-26-e2e-audit.md)):

## Critical (P0)

- **Login ↔ Register switch now refreshes auth config:** added
  `didUpdateWidget` in
  [auth_form.dart](../../client/lib/features/auth/auth_form.dart) (extracted
  alternate sign-in block into
  [auth_login_ways.dart](../../client/lib/features/auth/auth_login_ways.dart)
  to keep file budgets clean). Switching from `/login` to Register on an
  `invitation_only` server now fetches `/auth/config` and shows the
  **Invitation code** field; switching back clears errors and checks mail-off
  state.
- **Mobile `AppScaffold.paintTitle` layout fix:** updated
  [app.dart](../../client/lib/app.dart) so narrow viewports (`< bpNarrow`)
  place the page title below the top nav/utility bar across full width instead
  of crushing it into `86px`; wide viewports widen the right inset (`236`) to
  clear all 5 utility buttons including Bell.
- **Distinct destructive button grammar:** updated
  [block_button.dart](../../client/lib/theme/block_button.dart) so
  `BlockButtonVariant.danger` uses `Cobalt.warnAmber` with `Cobalt.lightInk`
  text/border (13:1 contrast) instead of identical Cobalt Blue to `primary`, and
  set `alignment: widget.expand ? Alignment.center : null` so non-expanded
  buttons hug their labels inside `Wrap` / `ListView` instead of stretching
  100% wide across PRD Desk, Project Evidence, GitHub Sync, Export, Workspace,
  and Profile.
- **Keyed workspace routes:** added `ValueKey(id)` to `/workspace/:id`,
  `/workspace/:id/ideas`, and `/workspace/:id/settings` in
  [router.dart](../../client/lib/router.dart) so switching workspaces never
  renders stale state.
- **Versions stack on phones:** updated
  [versions_stack.dart](../../client/lib/features/prd/versions_stack.dart) to
  clear `AppScaffold.utilityHeight` at the top and `Wrap` the bottom action
  row cleanly on narrow screens.

## High-impact UX & Visual (P1)

- **Scrollable, clean Export preview:** updated
  [export_page.dart](../../client/lib/features/prd/export_page.dart) to drop
  `maxLines: 8` truncation (bounded `420px` pane with explicit
  `ScrollController` + visible `Scrollbar`) and strip `<head>`/`<style>` markup
  from Print/PDF previews so readable text shows instead of raw CSS tags.
- **Audience View `zh-CN` localization:** added
  [audience_view_l10n.dart](../../client/lib/features/prd/audience_view_l10n.dart)
  plus `view.purpose.*` and `view.why.*` keys in `en_prd.dart` / `zh_prd.dart`
  so non-English readers no longer see hardcoded English `purpose` / `why`
  strings from the server.
- **Empty states:** added the `My work` heading to the empty state in
  [my_work_page.dart](../../client/lib/features/my_work/my_work_page.dart) and
  replaced the bare text empty state in
  [roadmap_progress_view.dart](../../client/lib/features/project/roadmap_progress_view.dart)
  with `BlockEmpty`.
- **Workspace invite sharing & refresh hygiene:** extracted
  [workspace_invite_card.dart](../../client/lib/features/workspace/workspace_invite_card.dart)
  with copy confirmation `SnackBar`, cleared `_progressFutures` on board reload,
  and skipped guaranteed-404 `roadmapProgress` fetches for withheld projects
  (`access == 'none'`) in
  [workspace_page.dart](../../client/lib/features/workspace/workspace_page.dart).
  Included a reload counter in `MyWorkSection`'s key in
  [dashboard_page.dart](../../client/lib/features/dashboard/dashboard_page.dart).
- **Interactive fixes:**
  - [prd_page.dart](../../client/lib/features/prd/prd_page.dart): flush dirty
    `editedTitle` before coach sends.
  - [coach_review.dart](../../client/lib/features/prd/coach_review.dart): keep
    review status line visible while the coach is busy.
  - [delete_account_section.dart](../../client/lib/features/profile/delete_account_section.dart):
    show inline `common.fieldRequired` error instead of closing silently on
    empty password.
  - [project_updates_feed.dart](../../client/lib/features/project/project_updates_feed.dart):
    hide Edit/Delete menu on read-only system events and decided proposals.
  - [roadmap_node_edit.dart](../../client/lib/features/project/roadmap_node_edit.dart):
    hide the clear action for an empty deadline and allow overdue dates.
    Reopening the picker uses the displayed day and expands the range to
    include it, so accepting the date cannot silently reschedule the task.

## Follow-up changes

- [History access](../../client/lib/features/prd/history_access.dart) keeps
  revisions and committed versions readable. The author can take snapshots.
  The author or a workspace admin can commit. A selector reaches older commits
  on phones. [Desk actions](../../client/lib/features/prd/prd_desk_actions.dart)
  distinguish the two histories, offer Audience view once, and name Export
  for both formats.
- **Rollout:** apply the companion server update (#77) and its
  `20270105120000_prd_admin_commit.sql` migration first. It fixes BUG-032
  and adds localized exports and Markdown print rendering. See the
  [role matrix](../design-qa/2026-12-26-e2e-audit.md#prd-history-access).
- [Audience views](../../client/lib/features/prd/audience_view_page.dart)
  and [exports](../../client/lib/api/client_prd.dart) request generated text
  in the selected language. The [preview](../../client/lib/features/prd/print_preview_text.dart)
  preserves readable line breaks and code. Changing language clears old output.
- The [dashboard preview](../../client/lib/features/dashboard/my_work_section.dart)
  prioritizes urgent work and shows three tasks with an option to expand.
  [Invitations](../../client/lib/features/profile/invitation_ledger.dart)
  show status and expiration, with ten more at a time. Workspace boards have
  one New project action per layout. Restricted cards skip private progress
  and show no fabricated totals. Field, checkbox, icon, dock and coach
  controls no longer repeat their own accessibility labels.
- [Restricted projects](../../client/lib/features/project/project_page.dart)
  let members request access or open their own tasks.
  [Evidence](../../client/lib/features/project/project_leaf_evidence.dart)
  loads five finished leaves at a time. The
  [dependency picker](../../client/lib/features/project/roadmap_dependency_picker.dart)
  continues past twelve matches. Both support retry.
- The [plan coach](../../client/lib/features/project/plan_coach.dart) and
  [worker](../../client/coach_agent/src/plan_harness.js) check the open branch,
  retaining project context for dependencies. The task route consumes only
  the prompt parameter. Project, roadmap and secondary PRD routes now reset
  when the target changes. [Urgent requests](../../client/lib/features/alerts/urgent_ask.dart)
  resolve inherited owners.

## Verification

The initial audit rechecked affected tests after failures. These are the
complete runs with both the server and client follow-up fixes applied:

- `flutter test --no-pub --dart-define=LIVE_AUTH_TEST=true -r expanded`:
  **1,062 passed**, including the [live auth switch](../../client/test/features/auth/auth_form_switch_test.dart)
  on an invitation-only server. `flutter test --platform chrome --no-pub test/web`:
  **23 passed**. Analyzer: eight existing info lints, no warnings or errors.
- `go test -count=1 ./...` under `server` passed on real local PostgreSQL
  with separate owner and app roles, including store, API, CLI and MCP.
  Coach worker: **57 passed** and rebuilt bundle verified.
- Live PRD agent and review streams delivered 40 and 32 text deltas and
  completed. The legacy message stream delivered 96 deltas and a final event.
  After the last error mapping change, all five PRD-only project chat
  refusals were rechecked on the rebuilt API.
- After a schema backup, `scripts/service.sh install` rebuilt the local
  service. Both endpoints answered. Verified the migration and policy,
  then checked registration, login and PRD actions in Chromium. See the
  [scenario matrix and limits](../design-qa/2026-12-26-e2e-audit.md#follow-up-journeys).

Review of #78 reproduced the [deadline picker regression](../../client/test/features/project/roadmap_deadline_tz_test.dart)
with noon UTC in Auckland and midnight UTC in Los Angeles. All five picker
cases passed in each zone after the fix, including dates on both sides of
the default range. The full client suite then passed **1,066 tests** with
the live invitation-only check enabled.
