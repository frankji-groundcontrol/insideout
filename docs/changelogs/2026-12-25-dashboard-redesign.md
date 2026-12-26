# 2026-12-25 — Dashboard redesign

## What changed

Replaced the static `Chapter 03 · Commit` poster card on `/dashboard` with live
cross-workspace state built solely on existing API endpoints:

- [`dashboard_data.dart`](../../client/lib/features/dashboard/dashboard_data.dart):
  loads projects, PRDs, and ideas per workspace in parallel (degrading
  gracefully on individual read errors), builds a newest-first `history` feed,
  computes per-workspace counts, and folds in pressed roadmap roots from
  `MyWorkSection` (preserving a single `GET /api/v1/roadmap/mine` call).
- [`home_summary_strip.dart`](../../client/lib/features/dashboard/home_summary_strip.dart):
  four live KPI blocks (`Ideas`, `PRDs`, `Projects`, `Needs attention`),
  4-across on wide screens and 2×2 on phone/tablet.
- [`home_start_card.dart`](../../client/lib/features/dashboard/home_start_card.dart):
  dynamic **Start here** recommendation based on real state (create workspace →
  review quiet project → continue latest PRD → refine open idea → capture first
  idea) plus clickable 3-step loop shortcuts (`Capture`, `Refine into PRD`,
  `Plan & ship`).
- [`home_history_section.dart`](../../client/lib/features/dashboard/home_history_section.dart):
  clickable **Recent history** timeline merging project updates, PRDs, and
  ideas newest-first (shows workspace label only when multiple workspaces
  exist).
- [`home_workspace_column.dart`](../../client/lib/features/dashboard/home_workspace_column.dart):
  create/join actions plus workspace cards showing live
  `ideas · PRDs · projects` counts and quick `Ideas` / `Open board` actions.
- [`home_field.dart`](../../client/lib/features/dashboard/home_field.dart),
  [`dashboard_page.dart`](../../client/lib/features/dashboard/dashboard_page.dart),
  [`my_work_section.dart`](../../client/lib/features/dashboard/my_work_section.dart):
  wired the redesigned layout with `BlockRefresh` pull-to-refresh and
  single-read `onPressedCount` folding.
- [`en_shell.dart`](../../client/lib/l10n/en_shell.dart) &
  [`zh_shell.dart`](../../client/lib/l10n/zh_shell.dart): added bilingual keys
  and dropped retired `home.chapter*`, `home.loopTrail`, and `home.loopTitle`.
- Tests: replaced `home_field_numeral_test.dart` with
  [`dashboard_redesign_test.dart`](../../client/test/features/dashboard/dashboard_redesign_test.dart).

- **Formatting polish (follow-up):** replaced the redundant header count
  subtitle with a clean `Dashboard` title, tightened KPI blocks into a single
  sleek row, moved `START HERE` eyebrow outside its card to align with
  `WORKSPACES`, unified **Recent history** into one hairline-divided ledger
  card, put actual workspace cards first with side-by-side `Ideas` /
  `Open board` buttons and proper singular/plural counts, and tucked compact
  Create/Join buttons into a horizontal row underneath.

## Verification

- `flutter analyze lib/features/dashboard lib/l10n test/features/dashboard` —
  no issues found.
- `flutter test test/features/dashboard/ test/phone_layout_test.dart test/l10n/ test/scans/ test/line_budget_test.dart test/theme/block_form_required_test.dart` —
  `67/67` passed.
- Every file under `client/lib/features/dashboard/` is `<= 224` lines (budget:
  350).

## Records

- Design QA: [2026-12-25-dashboard-redesign.md](../design-qa/2026-12-25-dashboard-redesign.md)
- Plan: [2026-12-25-dashboard-redesign.md](../plans/2026-12-25-dashboard-redesign.md)
