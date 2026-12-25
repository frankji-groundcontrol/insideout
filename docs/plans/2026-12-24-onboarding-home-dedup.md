# 2026-12-24 — Onboarding and home screen duplicate elements & responsive layout

## Goal

Audit the onboarding (`LandingPage`) and signed-in home (`DashboardPage` /
`HomeField`) surfaces against [`PRODUCT.md`](../../PRODUCT.md) and
[`DESIGN.md`](../../DESIGN.md), record the user's design-QA feedback, remove
duplicate visual elements on the landing page, and make the hero, client-entry
band, and signed-in home index card behave cleanly across mobile, tablet, and
desktop.

## Scope

- Remove the 4 duplicate `AssemblyDiagram` instances repeated above every
  `AssemblyStep` (which also repeated `landing.diagramAlt` 5 times for screen
  readers) and replace them with a squared 4-segment Cobalt-Neo step track.
- Remove the duplicate 56px cobalt disc in the landing closing CTA section.
- Remove the repeated `1:1` micro-tag from all 4 `StepPeek` cards and square
  the status dot in `_IdeaPeek`.
- Square the commit mark in `AssemblyDiagram` to match Cobalt-Neo and remove
  the unused `progress` mode.
- Make the `LandingPage` hero 2-column on wide screens (`>= Cobalt.bpWide`)
  and stacked on mobile/tablet so the headline, CTAs, and single animated loop
  diagram fit above the fold on desktop.
- Add a bilingual, responsive `ClientsBand` explaining how users enter across
  mobile/tablet, desktop web, and CLI/MCP agents.
- Stop stretching `_IndexCard` via `IntrinsicHeight` in `HomeField`, and pin
  the Commit index numeral to `03` (step 3 of the 5-step loop) rather than
  `workspaces.length`.

## Out of scope (reported to owner)

- Aligning the 4-step landing copy vs. 5-step home loop vs. 6-item
  `ProductDock` (`Capture`/`Ideas` and `Version`/`Commit` route pairs).
- Resolving the duplicate `New project` affordance on `WorkspacePage`
  (`QuickCaptureFab` + header/empty-state `BlockButton`).
- Adding concrete interactive sample content inside `StepPeek` cards.

## Checklist

- [x] Open plan and design-QA record
- [x] Write failing widget tests for duplicate removal, responsive hero, clients band, and `HomeField` numeral/height
- [x] Update `assembly_diagram.dart`, `assembly_step.dart`, `step_peek.dart`, `clients_band.dart`, `landing_page.dart`, and l10n tables
- [x] Update `home_field.dart`
- [x] Run `flutter analyze` and affected Flutter test suites (landing, dashboard, phone layout, l10n, scans, line budget)
- [x] Replace abstract wireframe `StepPeek` cards with concrete bilingual example cards (`step_peek.dart` + `step_peek_delivery.dart`) and add localized labels under `AssemblyDiagram` icons
- [x] Write changelog entry and update board row
