# 2026-12-25 — Dashboard redesign

## Comments

> "http://192.168.3.10:27173/dashboard Can you help me redesign this dashboard?
> When I look at it, I feel completely lost. There's not enough information, I
> have no idea what my past work history is, and I don't even know where to
> begin."

## What was wrong

- Half the desktop view was a static `Chapter 03 · Commit` poster card with
  zero user data.
- `MyWorkSection` disappeared completely when a user owned no delegated
  roadmap roots, leaving only bare workspace cards with no projects, PRDs,
  ideas, or timestamps.
- No chronological history of past work (recent ideas, PRDs, or project
  updates) and no contextual guidance on what to do next.

## Resolution

- Replaced the static poster card with a live summary strip (`Ideas`, `PRDs`,
  `Projects`, `Needs attention`), a dynamic **Start here** action card + 3-step
  loop shortcuts, a newest-first **Recent history** timeline across all
  workspaces (merging project updates, PRDs, and ideas), and workspace cards
  showing live item counts and quick navigation.
- Kept existing workspace creation/joining, `MyWorkSection`, and error/retry
  flows intact.

## Files

- [`client/lib/features/dashboard/dashboard_data.dart`](../../client/lib/features/dashboard/dashboard_data.dart)
- [`client/lib/features/dashboard/home_summary_strip.dart`](../../client/lib/features/dashboard/home_summary_strip.dart)
- [`client/lib/features/dashboard/home_start_card.dart`](../../client/lib/features/dashboard/home_start_card.dart)
- [`client/lib/features/dashboard/home_history_section.dart`](../../client/lib/features/dashboard/home_history_section.dart)
- [`client/lib/features/dashboard/home_workspace_column.dart`](../../client/lib/features/dashboard/home_workspace_column.dart)
- [`client/lib/features/dashboard/home_field.dart`](../../client/lib/features/dashboard/home_field.dart)
- [`client/lib/features/dashboard/dashboard_page.dart`](../../client/lib/features/dashboard/dashboard_page.dart)
- [`client/lib/l10n/en_shell.dart`](../../client/lib/l10n/en_shell.dart)
- [`client/lib/l10n/zh_shell.dart`](../../client/lib/l10n/zh_shell.dart)
- Record: [changelog](../changelogs/2026-12-25-dashboard-redesign.md)

### Follow-up — formatting polish

> "I feel like this is a bit too messy right now. The content is informative
> enough, but the formatting is just too messy."

The attached desktop screenshot showed:
- Redundant, ungrammatical header subtitle (`1 workspaces · 1 projects · 1 PRDs · 1 ideas`)
- Giant `Create a workspace` / `Join with a code` slabs pushing the actual
  workspace down, plus stacked full-width `Ideas` / `Open board` buttons inside
  the workspace card
- Three heavy bordered cast-shadow cards stacked for Recent history
- Misaligned column tops (`START HERE` inside its card vs `WORKSPACES` outside)

Resolution:
- Clean `Dashboard` heading (no redundant count subtitle).
- Compact single-row KPI blocks.
- Moved `START HERE` eyebrow outside its card to align horizontally with
  `WORKSPACES`, shortened recommendation titles, and added a 1px divider above
  the 3-step loop bar.
- Unified Recent history into a single `FieldCard` ledger with 1px hairlines.
- Put actual workspace cards first with side-by-side `Ideas` / `Open board`
  buttons, proper singular/plural counts (`1 idea · 1 PRD · 1 project`), and
  compact Create/Join buttons in a horizontal row below.

### Round 3 — 2026-12-25 (recent history scrollbar & full-width balance)

> "confused here, why not add scroll bar there? and what is the point keep that area empty? even weirder, disproportionate"

Resolution:
- Moved `RECENT HISTORY` full-width below the balanced 2-column
  `START HERE | WORKSPACES` row in
  [home_field.dart](../../client/lib/features/dashboard/home_field.dart) to
  eliminate the empty void under `WORKSPACES`.
- Bounded
  [home_history_section.dart](../../client/lib/features/dashboard/home_history_section.dart)
  at `340px` with a visible `Scrollbar(thumbVisibility: true)` and
  `ListView.separated`.
- Equalized row heights in
  [ideas_wall.dart](../../client/lib/features/workspace/ideas_wall.dart) and
  dropped the duplicate empty-body status text in
  [idea_poster.dart](../../client/lib/features/workspace/idea_poster.dart)
  spotted in the companion `/ideas` screenshot.
