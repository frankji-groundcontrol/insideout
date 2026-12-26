# 2026-12-26 — Thumb-sized frame on phones, and typing in Safari with a screen reader

Part of [the owner's choices](../plans/2026-12-26-owner-choices.md).

- **Phones:** every button of the top bar is 44×44 px. To make room, language,
  theme and logout moved into a "More" menu; Alerts and Profile stay outside.
  Dock buttons are 44 px high; on the narrowest screens (320 px) they are
  41 px wide, because all six stay visible.
- **Safari with a screen reader:** what was typed never reached the app, so
  nobody could log in. Flutter chooses its text input at the first field in
  use, and the login page has one before accessibility can be turned on. The
  page now starts again once per tab with accessibility on
  (`client/lib/safari_accessibility_web.dart`). Unsaved PRD edits still make
  the browser ask first.
- **Text to copy is read by screen readers.** Flutter's selectable text is an empty,
  disabled box to them. Kept unsaved text, export, invitation links, the reset code and
  diagram sources now use `theme/block_selectable.dart`.
- The closed page that keeps unsaved text starts below the top bar, and "Move to a
  project" says when there is no other project to choose.
- The top bar's code moved from `app.dart` to `chrome/utility_block.dart`.

Verification: `test/chrome/phone_targets_test.dart` at 320 and 360 px; live in
Chromium, Firefox, WebKit and an emulated iPhone 14. The Safari fix has no
unit test: only a real WebKit shows the fault.
