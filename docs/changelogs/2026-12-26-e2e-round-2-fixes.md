# 2026-12-26 — Round 2 E2E audit fixes

Fixed 13 verified P0/P1/P2 bugs found in the second audit pass on `main` @
`94091c8b` ([report](../design-qa/2026-12-26-e2e-round-2.md)):

- **P0:** guarded `_c.read!` in [roadmap_page_task.dart](../../client/lib/features/project/roadmap_page_task.dart); removed duplicate `mayLeaveEdits` call in [app_nav_block.dart](../../client/lib/chrome/app_nav_block.dart) (new regression test [app_nav_block_double_prompt_test.dart](../../client/test/chrome/app_nav_block_double_prompt_test.dart)); closed enclosing `PopupRoute` before navigating in [roadmap_prd_link.dart](../../client/lib/features/project/roadmap_prd_link.dart).
- **P1:** wrapped `ShadeChip` in `Flexible` inside [roadmap_step_box.dart](../../client/lib/features/project/roadmap_step_box.dart) and [roadmap_node_card.dart](../../client/lib/features/project/roadmap_node_card.dart); replaced hardcoded `top: 64` clearance with `MediaQuery.paddingOf(context).top + AppScaffold.utilityHeight + Cobalt.space2` in [roadmap_page.dart](../../client/lib/features/project/roadmap_page.dart), [project_page.dart](../../client/lib/features/project/project_page.dart), and [prd_desk.dart](../../client/lib/features/prd/prd_desk.dart); stripped query/fragment + added router fallback in [plan_coach.dart](../../client/lib/features/project/plan_coach.dart); stabilized `FutureBuilder` key in [urgent_ask.dart](../../client/lib/features/alerts/urgent_ask.dart); removed `_loads` from `MyWorkDetail` key in [my_work_page.dart](../../client/lib/features/my_work/my_work_page.dart).
- **P2:** filtered empty state in [deadlines_page.dart](../../client/lib/features/deadlines/deadlines_page.dart); `n.page != null` guard in [alerts_page.dart](../../client/lib/features/alerts/alerts_page.dart); `runSpacing` on Accept/Reject `Wrap` in [project_updates_feed.dart](../../client/lib/features/project/project_updates_feed.dart); moved `roadmapBranch` read out of `write.notDeleted` guard in [roadmap_node_delete.dart](../../client/lib/features/project/roadmap_node_delete.dart); added gap between marks in [my_work_row.dart](../../client/lib/features/my_work/my_work_row.dart).

## Verification

- `flutter analyze --no-fatal-infos`: 0 errors, 0 warnings (8 pre-existing `info` lints in `lib/api/`).
- `flutter test` across `chrome`, `my_work`, `deadlines`, `alerts`, `project`, `prd`, `scans`, `line_budget`, and `phone_layout`: 738 passed, 4 failed on first run (all resolved cleanly: 3 intentional contract tests reverted, 1 missing `user` in our new test); re-run of all 4 + `line_budget_test.dart` passed `21/21`.
- `./scripts/check-redaction.sh`: passed (0 findings).
- `./scripts/service.sh install`: rebuilt and started cleanly; re-verified phone Roadmap top clearance live in `browser-use`.
