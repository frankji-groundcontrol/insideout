# 2026-12-25 — Dashboard redesign

## Goal

Redesign `/dashboard` (`DashboardPage` / `HomeField`) so returning and
first-time users immediately see real workspace status, past work history, and
where to begin — replacing the static `Chapter 03 · Commit` poster card with
live data from existing API endpoints.

## Design

- **Header:** dashboard eyebrow, concise live overview subtitle, and primary
  `Capture an idea` CTA (plus pull-to-refresh via `BlockRefresh`).
- **Summary strip:** four Cobalt-Neo KPI blocks (`Ideas`, `PRDs`, `Projects`,
  `Needs attention`) — 4-across on wide screens (`>= Cobalt.bpWide`), 2×2 on
  phone/tablet.
- **Start here card:** dynamically recommends the single best next action from
  real state (create workspace → capture first idea → convert idea to PRD →
  continue latest PRD → review quiet/active project), alongside a clickable
  3-step loop bar (`Capture → PRD → Plan & ship`).
- **Main 2-column body (`>= Cobalt.bpWide`, stacked below):**
  - Left column: `MyWorkSection` (owned roadmap roots, overdue first) +
    `HomeHistorySection` (newest-first timeline merging real project updates,
    PRDs, and ideas across all workspaces, every item clickable).
  - Right column: create/join action cards + enhanced workspace cards with
    live `ideas · PRDs · projects` counts and quick `Ideas` jump.

## Checklist

- [x] Open plan and design-QA record
- [x] Write failing widget/unit tests for summary, history sorting, Start here states, and empty/error flows
- [x] Implement `dashboard_data.dart`, `home_summary_strip.dart`, `home_start_card.dart`, `home_history_section.dart`, `home_workspace_column.dart`
- [x] Rewire `home_field.dart`, `dashboard_page.dart`, `en_shell.dart`, `zh_shell.dart` (removing any unread keys)
- [x] Update `home_field_numeral_test.dart` to test the redesigned dashboard
- [x] Run `flutter analyze` and relevant Flutter test suites (dashboard, phone layout, l10n, scans, line budget)
- [x] Restart live dev servers on `0.0.0.0` and record changelog
