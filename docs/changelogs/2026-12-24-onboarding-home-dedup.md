# 2026-12-24 — Onboarding and home screen deduplication & responsive client band

## What changed

- **Single loop diagram on `LandingPage`:** removed the four duplicate
  `AssemblyDiagram` instances repeated above every `AssemblyStep` (which also
  repeated `landing.diagramAlt` five times for screen readers) and replaced them
  with a squared 4-segment Cobalt-Neo step meter (`_StepTrack`).
- **Squared commit mark and simpler `AssemblyDiagram`:** dropped the unused
  `AssemblyDiagramMode.progress` branch and switched the commit mark from a
  rounded rectangle and round stroke caps to squared Cobalt-Neo geometry while
  preserving the click-in animation and stagger timing.
- **Removed other landing duplicates:** dropped the duplicate 56×56 cobalt disc
  in the closing CTA section and the repeated `1:1` micro-tags on `StepPeek`
  cards; squared the status dot in `_IdeaPeek`.
- **Responsive desktop hero and `ClientsBand`:** placed the landing hero copy
  and single animated `AssemblyDiagram` side by side on wide screens
  (`>= Cobalt.bpWide`) while keeping a stacked mobile/tablet layout, and added
  a bilingual `ClientsBand` (`landing.client*` in `en_account.dart` /
  `zh_account.dart`) covering Mobile & tablet, Desktop web, and CLI & MCP
  agents.
- **Signed-in `HomeField` fixes:** removed `IntrinsicHeight` stretching so
  `_IndexCard` does not grow into a tall empty block beside a long workspace
  list, and pinned the Commit index numeral to `03` (step 3 of the 5-step
  loop) instead of `workspaces.length`.

- **Concrete onboarding illustrations (follow-up):** added localized labels
  under each icon in `AssemblyDiagram` (`Idea` / `PRD` / `Roadmap` / `Shipped`
  and Chinese equivalents) and replaced the grey wireframe bars in `StepPeek`
  (split into `step_peek.dart` + `step_peek_delivery.dart` under the 350-line
  budget) with one continuous bilingual example (**Offline reading mode** /
  **离线阅读模式**) spanning private idea, Coach serif Q&A + draft PRD scope,
  Roadmap tasks with owners/dates/status chips, and Commit/PR/Release evidence
  rows.

## Verification

- `flutter analyze lib/features/landing lib/features/dashboard lib/l10n test/features/landing test/features/dashboard`
  — no issues found. (Full-package `flutter analyze` reported only 8
  pre-existing `info` lints in `lib/api/`.)
- `flutter test test/features/landing/ test/features/dashboard/ test/widget_test.dart test/phone_layout_test.dart test/l10n/ test/scans/ test/line_budget_test.dart test/theme/ test/features/auth/`
  — all passing after tightening the side-by-side assertion in
  `client/test/features/landing/landing_dedup_test.dart` (re-run: `6/6` passed;
  all other suites `175` passed in the same run).
- Follow-up concrete illustrations: `flutter analyze lib/features/landing lib/l10n test/features/landing`
  — no issues found; `flutter test test/features/landing/ test/l10n/ test/scans/ test/line_budget_test.dart test/phone_layout_test.dart test/widget_test.dart`
  — `58/58` passed.
- All touched Dart files remain within the 350-line budget in
  `config/code-budget.json`.

## Records

- Design QA: [2026-12-24-onboarding-home-dedup.md](../design-qa/2026-12-24-onboarding-home-dedup.md)
- Plan: [2026-12-24-onboarding-home-dedup.md](../plans/2026-12-24-onboarding-home-dedup.md)
