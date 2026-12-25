# 2026-12-24 — "Remember me" login toggle and autofill hints

## What changed

- Added Cobalt-Neo squared checkbox widget
  [`client/lib/features/auth/remember_me_row.dart`](../../client/lib/features/auth/remember_me_row.dart).
- Updated [`client/lib/features/auth/auth_form.dart`](../../client/lib/features/auth/auth_form.dart)
  to wrap inputs in `AutofillGroup`, add `AutofillHints.password` /
  `AutofillHints.newPassword`, render **Remember me** (checked by default)
  between Password and Log in, and pass `rememberMe` to `Session.login`.
- Updated [`client/lib/session/session.dart`](../../client/lib/session/session.dart)
  with in-memory token fallback (`_memAccess` / `_memRefresh`) so
  `rememberMe: false` keeps the session in memory only (clearing persisted
  storage), and logins on insecure plain-HTTP non-localhost dev origins do not
  fail when Web Crypto (`crypto.subtle`) is unavailable.
- Added bilingual `login.rememberMe` strings to
  [`en_account.dart`](../../client/lib/l10n/en_account.dart) and
  [`zh_account.dart`](../../client/lib/l10n/zh_account.dart).
- Implemented the owner-selected **Option 1 ("Breakout Frame")** brand mark as
  [`client/lib/widgets/brand_mark.dart`](../../client/lib/widgets/brand_mark.dart)
  with explicit light and dark palettes and SVG masters
  ([`breakout-frame-light.svg`](../design-system/cobalt/icon-candidates/breakout-frame-light.svg),
  [`breakout-frame-dark.svg`](../design-system/cobalt/icon-candidates/breakout-frame-dark.svg)),
  replacing the plain cobalt discs in `LandingPage` and `AuthDoor` and fixing
  the vanished dark-mode shadow plate. Added contrast assertions in
  [`brand_mark_test.dart`](../../client/test/widgets/brand_mark_test.dart).
- Added unit and widget tests in
  [`client/test/features/auth/remember_me_test.dart`](../../client/test/features/auth/remember_me_test.dart).

## Verification

- `flutter analyze lib/features/auth lib/session lib/l10n test/features/auth test/session`
  — no issues found.
- `flutter test test/features/auth/ test/session/ test/scans/ test/line_budget_test.dart test/l10n/`
  — `119/119` passed.
- File lengths: `auth_form.dart` (340), `remember_me_row.dart` (71),
  `session.dart` (229).
