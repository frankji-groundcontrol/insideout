# 2026-12-24 — Logo concepts and "Remember me" login option

## Comments

> "First, I think you should use the image generation feature to create an
> icon for our project logo. Feel free to use your imagination and design a
> few options so we can look at them one by one.
>
> Second, can we add a 'remember me' feature for users? Having to log in
> every time is pretty tedious."

The attached screenshot highlighted the plain blue circular brand marks in the
AppBar and `AuthDoor`, and the space between the Password field and the Log in
button.

## Resolution

- **Remember me:** added a Cobalt-Neo squared checkbox (`RememberMeRow`,
  checked by default) between Password and Log in, wrapped `AuthForm` in
  `AutofillGroup` with `AutofillHints.password` / `newPassword`, and updated
  `Session.login` / `applyAuthProfile` to persist tokens only when checked
  (keeping tokens in memory for the current tab when unchecked or when Web
  Crypto storage is unavailable on plain-HTTP non-localhost dev origins).
- **Logo options:** generated candidate app-icon concepts via the
  `image-generator` subagent into the conversation artifact directory for
  review. Owner selected **Option 1 ("Breakout Frame")** — implemented as the
  resolution-independent vector `BrandMark` (adapting to light/dark themes) in
  the AppBar and `AuthDoor`, plus SVG source
  [`breakout-frame-light.svg`](../design-system/cobalt/icon-candidates/breakout-frame-light.svg)
  and
  [`breakout-frame-dark.svg`](../design-system/cobalt/icon-candidates/breakout-frame-dark.svg).

### Follow-up — dark/light logo contrast

> "Right, so for the logo, you need to create both dark and light versions.
> The reason is that certain parts of it might get lost against the background
> depending on which version is used."

On dark ground (`#0B0D12`), the emerging block's offset shadow previously
used `Cobalt.lightInk` (`#0B0D12`) and vanished completely. Split into explicit
light and dark variants pinned by contrast assertions in
[`brand_mark_test.dart`](../../client/test/widgets/brand_mark_test.dart)
(every part >= 3:1 on both `surfaceBase` and `surfaceRaised`, and shadow vs
front block >= 2:1).

## Files

- [`client/lib/widgets/brand_mark.dart`](../../client/lib/widgets/brand_mark.dart)
- [`client/lib/features/landing/landing_page.dart`](../../client/lib/features/landing/landing_page.dart)
- [`client/lib/features/auth/auth_door.dart`](../../client/lib/features/auth/auth_door.dart)
- [`client/lib/features/auth/remember_me_row.dart`](../../client/lib/features/auth/remember_me_row.dart)
- [`client/lib/features/auth/auth_form.dart`](../../client/lib/features/auth/auth_form.dart)
- [`client/lib/session/session.dart`](../../client/lib/session/session.dart)
- [`client/lib/l10n/en_account.dart`](../../client/lib/l10n/en_account.dart)
- [`client/lib/l10n/zh_account.dart`](../../client/lib/l10n/zh_account.dart)
- Record: [changelog](../changelogs/2026-12-24-remember-me-and-logo-concepts.md)
