# 2026-12-25 — Ideas wall confusion

Design QA feedback on `/workspace/<id>/ideas` (`IdeasPage` / `IdeaPoster`)
and the surrounding `AppScaffold` / `ProductDock` chrome.

## Feedback

> "I am kind of confused here"
>
> *(Screenshot of `http://127.0.0.1:27173/workspace/185ae13a-8b88-4871-8626-ba74d592e7a3/ideas`.)*

## Observations confirmed in code

1. **No way back / no workspace context:** `IdeasPage` passes neither `title`
   nor a breadcrumb to `AppScaffold`, and `ProductDock` has no Dashboard or
   Workspace board item. The top-right utility dock only holds language, theme,
   profile, and logout.
2. **Duplicate & unclear dock items:** `Capture` appears both in the center
   capture bar and in `ProductDock` (where both `Capture` and `Ideas` only
   focus the input on this route). `Version` and `Commit` sit dimmed with no
   explanation when `LoopFocus.prdId` is unset.
3. **Missing conversion status & misleading timestamp:** `IdeaPoster` hides
   `idea.status` whenever `idea.content` is non-empty, leaving only a
   `touched 1d ago` chip (computed from `idea.createdAt`, not `updatedAt`) and
   an ambiguous `PRD ->` button.
4. **Terminology mismatch & cryptic footer:** cards say `PRD ->` while the
   dock says `Version` / `Commit`, and the wall ends with a bare
   `"No tags. No folders."` line over large empty space.
5. **Visual clutter/leftover motif:** the oversized centered `IDEAS` heading
   and faint circular disc inside `IdeaPoster` clash with the tighter
   dashboard layout and square Breakout Frame mark.

## Decision / Resolution

Implemented the Ideas wall polish in
[changelog](../changelogs/2026-12-25-ideas-and-coach-ux.md):

- Added clickable `Dashboard / <Workspace> / Ideas` breadcrumb and left-aligned
  heading + one-line workflow subtitle via `IdeasHeader` (`ideas_header.dart`),
  split wall layout into `ideas_wall.dart` (keeps `ideas_page.dart` under the
  350-line budget).
- Removed `"No tags. No folders."` and the leftover circular disc motif.
- Always show a status `ShadeChip` (`Converted` / `Inbox` / `Refining` /
  `Dropped`), replaced `touched {when}` with honest `Created {when}`, and
  labeled converted-idea buttons `Open PRD` instead of bare `PRD`.
- Preserved the frozen 6-item `ProductDock` lock chrome; breadcrumb provides
  direct exit back to Dashboard and the Workspace board.

## Affected files

- [ideas_page.dart](../../client/lib/features/workspace/ideas_page.dart)
- [ideas_header.dart](../../client/lib/features/workspace/ideas_header.dart)
- [ideas_wall.dart](../../client/lib/features/workspace/ideas_wall.dart)
- [idea_poster.dart](../../client/lib/features/workspace/idea_poster.dart)
- [en_workspace.dart](../../client/lib/l10n/en_workspace.dart)
- [zh_workspace.dart](../../client/lib/l10n/zh_workspace.dart)
