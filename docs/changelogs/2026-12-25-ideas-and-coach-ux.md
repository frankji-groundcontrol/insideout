# 2026-12-25 — Ideas wall & Coach chat UX polish

Resolved two live UX confusion reports from design QA:

## Coach chat window

- **Hide welcome intro while waiting on first reply:** changed
  `CoachAgentTranscript`
  ([coach_agent_transcript.dart](../../client/lib/features/prd/coach_agent_transcript.dart))
  to `!busy && messages.every((m) => m.role == 'user')` so `CoachIntro` and its
  *"Try asking"* chips disappear immediately when the user sends a message
  instead of dropping under the prompt while the coach is thinking, while still
  offering a framed starter card on a fresh converted-idea chat with no turn in
  flight.
- **Label and frame the empty-state intro:** updated `CoachIntro`
  ([coach_chat.dart](../../client/lib/features/prd/coach_chat.dart)) and
  `CoachSuggestions`
  ([coach_suggestions.dart](../../client/lib/features/prd/coach_suggestions.dart))
  to sit inside a hairline-bordered `Cobalt.dark.surfaceRaised` panel with a
  cobalt square mark, uppercase `COACH` eyebrow, and divider above the chips.
- **Distinguish `You` vs `Coach` messages:** updated `CoachMessage`
  ([coach_message.dart](../../client/lib/features/prd/coach_message.dart)) so
  user messages align right (max 85% width) in a hairline-bordered raised block
  with a `3px` cobalt right accent edge, while coach replies stay left-aligned
  full width with a cobalt square mark and uppercase `COACH` label.

## Ideas wall

- **Breadcrumb & clearer header:** extracted
  [ideas_header.dart](../../client/lib/features/workspace/ideas_header.dart)
  (`Dashboard / <Workspace> / Ideas` clickable links, left-aligned heading,
  one-line workflow subtitle) and split the wall layout into
  [ideas_wall.dart](../../client/lib/features/workspace/ideas_wall.dart) to
  keep [ideas_page.dart](../../client/lib/features/workspace/ideas_page.dart)
  well under the 350-line budget. Removed the cryptic `"No tags. No folders."`
  footer and fetched the workspace title cleanly with non-fatal fallback.
- **Honest cards & status badges:** updated
  [idea_poster.dart](../../client/lib/features/workspace/idea_poster.dart) to
  remove the leftover circular disc motif, always render a status `ShadeChip`
  (`Converted` / `Inbox` / `Refining` / `Dropped`), label the `createdAt` chip
  `Created {when}` instead of `touched {when}`, and label converted-idea CTAs
  `Open PRD` instead of bare `PRD`.
- **Locale parity:** added `idea.wallLead`, `idea.created`, and `idea.openPrd`;
  removed retired `idea.touched`, `idea.noFolders`, and now-unused `prd.title`
  across `en_workspace.dart`, `zh_workspace.dart`, `en_prd.dart`, and
  `zh_prd.dart`.

- **Tooltip & card layout on `CoachChange`:** wrapped the change record in
  [coach_change.dart](../../client/lib/features/prd/coach_change.dart) in a
  compact Cobalt-Neo card (`Cobalt.dark.surfaceRaised`, hairline border, `3px`
  cobalt left edge) with the section title on top, `Your words`/`Hide` and
  `Undo` paired neatly on one action row (never orphaned), and expanded proof
  quotes separated by a 1px divider with a 2px cobalt left rail. Added a
  bilingual `Tooltip` (`coach.proof.tooltip` / `coach.proof.hideTooltip` in
  `en_prd.dart` and `zh_prd.dart`).

## Global Back/Dashboard navigation & dock focus

- **Persistent top-left Back + Dashboard block:** added
  [app_nav_block.dart](../../client/lib/chrome/app_nav_block.dart) and mounted
  it in [app.dart](../../client/lib/app.dart) (`AppScaffold`) on every
  signed-in route except `/` and `/dashboard`. Because internal navigation uses
  `context.go(...)`, Back falls back to the logical parent route when
  `router.canPop()` is false, and both buttons guard unsaved edits via
  `mayLeaveEdits(context)`. Adjusted `paintTitle` left inset (`112`) so titles
  never overlap it.
- **Un-dimmed `ProductDock` after cold PRD loads:** added optional
  `notify: true` to `LoopFocus.rememberWorkspace` / `rememberProject`
  ([loop_focus.dart](../../client/lib/chrome/loop_focus.dart)) and passed it
  from `PrdPage._load()`
  ([prd_page.dart](../../client/lib/features/prd/prd_page.dart)) so `Capture`,
  `Ideas`, and (when linked) `Roadmap`/`Evidence` enable immediately once the
  PRD loads.
- Added `nav.back` (`Back` / `返回`) to `en_shell.dart` and `zh_shell.dart`.

## Dashboard balance, scrollable history & equal-height idea cards

- **Balanced Dashboard grid:** moved `RECENT HISTORY` full-width below the
  `START HERE | WORKSPACES` 2-column row in
  [home_field.dart](../../client/lib/features/dashboard/home_field.dart) to
  remove the empty void under `WORKSPACES`.
- **Scrollable history ledger:** converted
  [home_history_section.dart](../../client/lib/features/dashboard/home_history_section.dart)
  to a bounded (`maxHeight: 340`) `ListView.separated` with a visible
  `Scrollbar(thumbVisibility: true)`.
- **Equal-height idea cards & no duplicate status text:** replaced `Wrap` in
  [ideas_wall.dart](../../client/lib/features/workspace/ideas_wall.dart) with
  row-chunked `IntrinsicHeight` rows, aligned bottom controls via
  `MainAxisAlignment.spaceBetween` in
  [idea_poster.dart](../../client/lib/features/workspace/idea_poster.dart), and
  omitted the redundant body text when `idea.content` is empty.

## Joined with task management (2026-12-26)

- Workspace cards name the owner and managers; the roadmap's coach keeps its own introduction in
  the new frame.
- A project closed to the reader stays out of Recent history and Start here.
- The roadmap's view toggles move into the page below 744 px, where the Back block covered them.

## Verification

- `flutter analyze lib/features/prd lib/features/workspace lib/l10n test/features/prd test/features/workspace test/theme/cobalt950_slabs_test.dart` → `No issues found!`
- `flutter test test/features/prd/coach_agent_panel_test.dart test/features/prd/coach_intro_and_roles_test.dart test/features/workspace/ test/theme/cobalt950_slabs_test.dart test/l10n/ test/scans/ test/line_budget_test.dart test/phone_layout_test.dart` → `102/102` passed (including new tests [ideas_ux_test.dart](../../client/test/features/workspace/ideas_ux_test.dart) and [coach_intro_and_roles_test.dart](../../client/test/features/prd/coach_intro_and_roles_test.dart)).
- Rebuilt static `--profile --no-web-resources-cdn` web bundle for `27173`.
