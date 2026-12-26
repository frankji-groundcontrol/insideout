# 2026-12-25 — Back navigation & dimmed dock on `/prd/:id`

Design QA feedback on `/prd/<id>` (`PrdPage` / `AppScaffold` / `LoopFocus`).

## Feedback

> "I cannot go back to last page?"
>
> *(Screenshot of `http://127.0.0.1:27173/prd/87415f6b-c46b-47d5-b0a7-2d9598d0c960` showing no Back/Home button and dimmed `Capture`, `Ideas`, `Roadmap`, and `Evidence` dock items.)*

## Root causes confirmed in code

1. **No Back / Dashboard control in `AppScaffold`:** every internal link in
   the app uses `context.go(...)`, replacing the router stack so users often
   had no in-app way back on any signed-in screen (not only Ideas).
2. **Silent `LoopFocus` setters left `ProductDock` disabled on cold PRD load:**
   `rememberWorkspace` and `rememberProject` (when `prdCommitted` is omitted)
   did not notify listeners, so after `PrdPage._load()` fetched the PRD, the
   dock never rebuilt to enable `Capture` / `Ideas` / `Roadmap` / `Evidence`.

## Decision / Resolution

- Added [app_nav_block.dart](../../client/lib/chrome/app_nav_block.dart) — a
  top-left **Back (`←`) + Dashboard (`Home`)** block mounted by `AppScaffold`
  on every signed-in route except `/` and `/dashboard`. Guards navigation with
  `mayLeaveEdits(context)` and falls back to the logical parent route when
  `router.canPop()` is false.
- Adjusted `AppScaffold`'s `paintTitle` left inset (`112`) so titles clear the
  top-left nav block cleanly.
- Added `notify: true` option to `LoopFocus.rememberWorkspace` /
  `rememberProject` and passed it from `PrdPage._load()` so `ProductDock`
  enables `Capture`, `Ideas`, and (when linked) `Roadmap`/`Evidence` as soon
  as the PRD loads.
- Added `nav.back` (`Back` / `返回`) to `en_shell.dart` and `zh_shell.dart`.

## Affected files

- [app_nav_block.dart](../../client/lib/chrome/app_nav_block.dart)
- [app.dart](../../client/lib/app.dart)
- [loop_focus.dart](../../client/lib/chrome/loop_focus.dart)
- [prd_page.dart](../../client/lib/features/prd/prd_page.dart)
- [en_shell.dart](../../client/lib/l10n/en_shell.dart)
- [zh_shell.dart](../../client/lib/l10n/zh_shell.dart)
