# 2026-12-24 — Keep language and theme toggles working on insecure web origins

## Cause

When Flutter web is opened over plain HTTP on a non-localhost host (e.g., a
LAN dev IP), browsers disable Web Crypto (`window.crypto.subtle`), causing
`flutter_secure_storage` (`SecureSettingsStore`) to throw on read and write.
Because `Appearance.toggleLocale()` and `Appearance.toggleTheme()` awaited
`_store.write(...)` before calling `notifyListeners()`, neither language nor
theme switching updated the UI.

## What changed

- [`client/lib/session/appearance.dart`](../../client/lib/session/appearance.dart):
  emit `notifyListeners()` before persisting in `toggleLocale()` and
  `toggleTheme()`, and catch storage errors in `hydrate()` and `_persist()`.
- [`client/test/session/appearance_test.dart`](../../client/test/session/appearance_test.dart):
  added a regression test with a throwing `SettingsStore`.

## Verification

- `flutter analyze lib/session/appearance.dart test/session/appearance_test.dart`
  — no issues found.
- `flutter test test/session/ test/line_budget_test.dart` — passing after
  initializing the test binding.

## Note

`SecureTokenStore` was intentionally left unchanged so auth tokens are never
silently downgraded to unencrypted web storage. Over plain HTTP LAN dev URLs,
use `http://localhost:27173` (or SSH port-forwarding / HTTPS) for full Web
Crypto persistence of login tokens.
