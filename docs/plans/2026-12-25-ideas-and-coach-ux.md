# 2026-12-25 — Ideas wall & Coach chat UX polish

Source feedback:
- [2026-12-25 — Ideas wall confusion](../design-qa/2026-12-25-ideas-wall-confusion.md)
- [2026-12-25 — The coach as a bubble, its rendering, pictures and search](../design-qa/2026-12-25-coach-bubble-and-rendering.md)

## Goal

Fix the two UX confusion points reported live on `27173`:

1. **Coach chat window:** stop showing `CoachIntro` below the user's first
   message while the coach is thinking, and clearly separate `You` messages
   from `Coach` messages and the welcome card.
2. **Ideas wall (`/workspace/<id>/ideas`):** add clickable `Dashboard /
   <Workspace> / Ideas` breadcrumb navigation, left-align the header with a
   clear one-line workflow subtitle, remove the cryptic `"No tags. No
   folders."` footer and leftover circular disc, always show the idea status
   badge, fix the misleading `touched` (`createdAt`) chip to `Created`, and
   label converted-idea buttons `Open PRD` instead of bare `PRD`.

## Checklist

- [x] Hide `CoachIntro` once `messages.isNotEmpty` in `coach_agent_transcript.dart`.
- [x] Frame `CoachIntro` as a labeled empty-state panel in `coach_chat.dart`.
- [x] Distinguish `You` vs `Coach` messages visually in `coach_message.dart`.
- [x] Update `ideas_page.dart` with breadcrumb, left-aligned header/lead, and remove `idea.noFolders` (split into `ideas_header.dart` and `ideas_wall.dart`).
- [x] Update `idea_poster.dart` with status badge, `Created` label, `Open PRD` CTA, and remove circular disc.
- [x] Update `en_workspace.dart` / `zh_workspace.dart` keys (and drop unused `prd.title` from `en_prd.dart` / `zh_prd.dart`).
- [x] Add/update focused widget tests covering both fixes.
- [x] Run `flutter analyze` and affected `flutter test` suites (`102/102` passed).
- [x] Rebuild `client/build/web` (`--profile --no-web-resources-cdn`) so `27173` serves the fixes.
- [x] Record changelog entry and verify `docs/` indexes.

## Verification targets

- `flutter analyze lib/features/prd lib/features/workspace lib/l10n test/features/prd test/features/workspace test/theme/cobalt950_slabs_test.dart` exits 0.
- Targeted `flutter test` passes across coach, ideas, l10n, scans, phone layout, cobalt950 slabs, and line budget tests.
- Live headless Chrome check confirms the updated web bundle mounts cleanly.

## Review note

Small, surgical UI polish touching presentation files only (no API, schema, or
state-machine changes); formal multi-role plan review skipped.
