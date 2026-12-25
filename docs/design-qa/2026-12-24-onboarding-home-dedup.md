# 2026-12-24 — Onboarding and home screen duplicates and client views

## Comments

> "What do you think the purpose of this app is? And what kind of content
> should our onboarding page (the home screen) display, what issues does the
> current display have, and how might users come in through different clients:
> like mobile, tablet, or desktop?
>
> You need to check whether the information matches what we want to show users
> depending on the client they use, and if there's a better way to display it
> so users immediately understand what the app does. Also, across different
> clients, we have full and great animations and visuals. I noticed some
> duplicate elements in there, so please take a look and have the frontend
> fixed."

## What was wrong

- **Five copies of `AssemblyDiagram` on `LandingPage`:** once in the hero
  (`landing_page.dart`) and once more above each of the four `AssemblyStep`
  blocks (`assembly_step.dart`), all announcing the same `landing.diagramAlt`
  label.
- **Duplicate closing brand disc:** a 56×56 plain cobalt circle repeated in
  the closing CTA section below the 22×22 AppBar mark.
- **Repeated `1:1` badge and circle dot in `StepPeek`:** every preview card
  carried the same `1:1` micro-tag, and `_IdeaPeek` used a circular dot
  instead of a Cobalt-Neo square block.
- **Pre-Neo commit mark:** `AssemblyDiagram` drew a rounded square
  (`Radius.circular(7)`) with round stroke caps.
- **Desktop hero wasted width and lacked client context:** the hero stayed a
  single 720px stacked column even on desktop, and the page gave no indication
  of mobile/tablet, desktop web, or CLI/MCP entry points.
- **Signed-in Home numeral mismatch and stretch:** `HomeField` passed
  `workspaces.length` into `Chapter {n} · Commit` and wrapped the row in
  `IntrinsicHeight`, stretching `_IndexCard` as workspaces grew.

## Resolution

- Kept a single animated `AssemblyDiagram` in the hero, squared its commit
  mark, and replaced the four repeated diagrams in `AssemblyStep` with a
  squared 4-segment progress track.
- Removed the duplicate 56×56 cobalt disc in the closing CTA and the repeated
  `1:1` tags in `StepPeek`; squared `_IdeaPeek`'s dot.
- Switched the `LandingPage` hero to a 2-column layout on wide screens
  (`>= Cobalt.bpWide`) and added a responsive bilingual `ClientsBand` for
  mobile/tablet, desktop web, and CLI/MCP agents.
- Fixed `HomeField` to drop `IntrinsicHeight` stretching and show `03`
  (Commit, step 3 of the 5-step loop) instead of `workspaces.length`.
- Also noted (left unchanged pending owner choice): `ProductDock` route pairs
  (`Capture`/`Ideas`, `Version`/`Commit`), duplicate `New project` controls on
  `WorkspacePage`, and the 4-step vs 5-step copy mismatch.

## Files

- [`client/lib/features/landing/landing_page.dart`](../../client/lib/features/landing/landing_page.dart)
- [`client/lib/features/landing/assembly_diagram.dart`](../../client/lib/features/landing/assembly_diagram.dart)
- [`client/lib/features/landing/assembly_step.dart`](../../client/lib/features/landing/assembly_step.dart)
- [`client/lib/features/landing/step_peek.dart`](../../client/lib/features/landing/step_peek.dart)
- [`client/lib/features/landing/step_peek_delivery.dart`](../../client/lib/features/landing/step_peek_delivery.dart)
- [`client/lib/features/landing/clients_band.dart`](../../client/lib/features/landing/clients_band.dart)
- [`client/lib/features/dashboard/home_field.dart`](../../client/lib/features/dashboard/home_field.dart)
- [`client/lib/l10n/en_account.dart`](../../client/lib/l10n/en_account.dart)
- [`client/lib/l10n/zh_account.dart`](../../client/lib/l10n/zh_account.dart)
- Record: [changelog](../changelogs/2026-12-24-onboarding-home-dedup.md)

## Follow-up comment — concrete onboarding illustrations

> "Take a look at the illustrations in onboarding. I actually don't understand
> them. Based on what's provided right now, I don't know what I'm supposed to
> do because they're just too abstract.
>
> Can we make them a bit more concrete instead of having everything be so
> abstract? I'd like to see more concrete examples or displays."

### What was wrong

- `AssemblyDiagram` showed four unlabeled icons (spark, page, tree, check).
- All four `StepPeek` cards used grey skeleton bars instead of readable
  examples, giving first-time visitors no clue what an Idea, PRD, Roadmap, or
  shipped evidence row actually looks like.

### Resolution

- Added localized Flutter text labels (`Idea`, `PRD`, `Roadmap`, `Shipped` /
  `想法`, `PRD`, `路线图`, `交付`) directly beneath each icon in
  `AssemblyDiagram`, centered and animated in step with each icon.
- Replaced the wireframe bars in `StepPeek` (split into `step_peek.dart` and
  `step_peek_delivery.dart` to stay within the 350-line budget) with one
  continuous bilingual example (**Offline reading mode** / **离线阅读模式**):
  private idea capture, Coach serif Q&A + v0.1 draft scope, Roadmap tasks with
  owners/dates/status chips, and Commit/PR/Release evidence rows with the
  three 7-digit hex commit hashes.
