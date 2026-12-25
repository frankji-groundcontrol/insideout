# 2026-12-24 — Show/hide password toggle in `BlockField`

## What changed

- Updated [`client/lib/theme/block_field.dart`](../../client/lib/theme/block_field.dart)
  so obscured fields (`obscure: true`) render a trailing visibility toggle
  button inside the fixed 44px / 40px box using `BlockFocus`, `Tooltip`, and
  `Semantics`.
- Wired bilingual `login.showPassword` / `login.hidePassword` labels across
  `AuthForm` (login & register), `ResetPasswordPage`, and
  `DeleteAccountSection`.
- Added a widget test in
  [`client/test/theme/block_field_test.dart`](../../client/test/theme/block_field_test.dart).

## Verification

- `flutter analyze lib/theme/block_field.dart lib/features/auth lib/features/profile lib/l10n test/theme/block_field_test.dart`
- `flutter test test/theme/ test/features/auth/ test/features/profile/ test/scans/ test/line_budget_test.dart test/l10n/`
