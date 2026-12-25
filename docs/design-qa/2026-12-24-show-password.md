# 2026-12-24 — Show password toggle

## Comments

> "Let's add a 'show password' option here. Sometimes users might worry about
> making a typo."

The attached screenshot highlighted the right inside edge of the password
input in the login modal.

## Resolution

- Added a built-in visibility toggle (`Icons.visibility_outlined` /
  `Icons.visibility_off_outlined` wrapped in `BlockFocus` + `Tooltip` +
  `Semantics`) to `BlockField` whenever `obscure: true`, keeping the exact
  44px outer height (40px dense).
- Passed localized `login.showPassword` / `login.hidePassword` labels across
  `AuthForm` (login & register), `ResetPasswordPage`, and
  `DeleteAccountSection`.

## Files

- [`client/lib/theme/block_field.dart`](../../client/lib/theme/block_field.dart)
- [`client/lib/features/auth/auth_form.dart`](../../client/lib/features/auth/auth_form.dart)
- [`client/lib/features/auth/reset_password_page.dart`](../../client/lib/features/auth/reset_password_page.dart)
- [`client/lib/features/profile/delete_account_section.dart`](../../client/lib/features/profile/delete_account_section.dart)
- [`client/lib/l10n/en_account.dart`](../../client/lib/l10n/en_account.dart)
- [`client/lib/l10n/zh_account.dart`](../../client/lib/l10n/zh_account.dart)
- Record: [changelog](../changelogs/2026-12-24-show-password.md)
