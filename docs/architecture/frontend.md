# Frontend

Railway production serves the **Flutter 3** client under `client/` (see
[`docs/plans/2026-08-17-flutter-client.md`](../plans/2026-08-17-flutter-client.md)).
The visual language is **Cobalt-Neo** — one hue, squared blocks on a
field, bottom dock ([decree](../../DESIGN.md),
[lock](../design-system/cobalt/README.md),
[restyle](../plans/2026-09-18-cobalt-flutter.md),
[block-craft component layer](../changelogs/2026-10-07-frontend-block-craft.md)).
The Nuxt 4 tree was deleted 2026-08-18
([changelog](../changelogs/2026-08-18-delete-nuxt-app.md)).

## Production: Flutter (`client/`)

Hand-written Dart HTTP client (Dio), Bearer access tokens,
`flutter_secure_storage`, `go_router`, Provider, zh-CN / en-US strings
(default zh-CN). Targets: web, iOS, Android.

### Transport

Hosted web is built with `--dart-define=API_BASE=/api/v1`. nginx on the
Railway `app` service serves the static Flutter bundle and proxies
`/api/` to `$NGINX_API_UPSTREAM` (default `http://server.railway.internal:8080`,
looked up per request; buffering off for Coach SSE). Native and `flutter run` use the public Go URL
(`https://<server-host>/api/v1`). Login and
register still set httpOnly cookies (unused by Flutter web) and also
return top-level `accessToken` / `refreshToken`.

### Staying signed in

- The token pair is in secure storage, shared by all tabs. With "Remember me"
  off it is in this tab's `sessionStorage` instead (`TabTokenStore`): a reload
  keeps it, closing the tab drops it. It is plain text there, as readable to a
  script on the page as the secure copy, whose key is in the browser too.
- A refresh token works once. `Session` reads the shared store before its own
  copy, so a tab carries on with a pair another tab renewed. A pair of another
  account is ignored.
- When the server refuses to renew a session, `Session.ended` is set and the
  person stays on their page: `askWhenSessionEnds` (called by `buildRouter`)
  puts a password dialog over it, and no request carries a token until they are
  back. What they typed stays in the page and is not stored.
- A sign-out in another tab empties the shared store. `Session` notices it at the
  browser's storage event (`storage_watch.dart`) and before each request, which
  the alerts make on coming back to the tab. It then ends this session too. When
  `holdsText` (`features/prd/unsaved_edits.dart`) finds text that would be lost,
  `SessionGate` hides the page behind the dialog; else the login page opens. Only
  a PRD and the profile know what is saved, so on any other page, and in a
  dialog, text in any field counts.
- When the stored login cannot be checked at start (offline, 5xx), the tokens
  and the address stay and the page offers Retry (`Session.unreachable`).
- A signed-out visitor to an inner page goes to `/login?from=<path>` and lands
  there after signing in. `afterSignIn` takes paths of this app only.
- An emailed sign-in link opens in a new tab. `session/emailed_page.dart` keeps the
  page it was asked from in this browser's storage, for a day and one use; the
  email names no page. In another browser the link opens the dashboard.
- `ApiClient` gives each request that creates something an `Idempotency-Key`
  (`api/client_once.dart`) and sends the same one when the same request is made
  again after a lost answer ([server side](./backend.md#one-run-per-key)).
- Secrets in emailed links (`?token=`, `?invite=`) are taken out by the router's
  redirect (`secret_query.dart`), so they never get into the address the router
  writes to the browser history.

Web uses `usePathUrlStrategy()` so product paths (`/login`,
`/dashboard`, `/workspace/:id`, …) are real URLs; nginx `try_files`
falls back to `index.html`.

### Layout

```
client/lib/
  main.dart           hydrate session + appearance; path URL strategy
  safari_accessibility_web.dart  restart with accessibility on, so typing works in Safari
  app.dart            MaterialApp.router + signed-in AppScaffold + dock
  theme/              Cobalt tokens + ThemeData (light/dark); the block_*
                      primitives, one concern per file (button, field, modal,
                      focus ring, chrome: banners/loaders/tags, states)
  chrome/             bottom dock + last-loop focus
  router.dart         current product paths, last of all the page for an unknown one
  session/            Session, Appearance, auth redirect
  api/                client.dart is a library over per-resource part files
                      (core, auth, workspace, project, roadmap, prd, stream);
                      models.dart is a barrel over
                      models_{session,project,roadmap,prd}; request builders,
                      errors, SSE transport
  features/           landing, auth (AuthDoor), dashboard (with My work),
                      workspace, profile;
                      my_work (`/my-work`: the caller's tasks across projects;
                      my_work_data.dart holds the rules, the page three angles
                      over it, the open task sits in `?task=`);
                      deadlines (`/deadlines`, and how a date is answered);
                      project (project page and the roadmap: page, its
                      controller (nodes, progress, presence, cursors, stream
                      retries), header, breadcrumb, bands, the canvas (one
                      level of steps ordered by lifted dependencies in
                      roadmap_step_flow.dart, drawn by the layered layout in
                      roadmap_flow_layout*.dart, more than four steps
                      without links in rows below it, step box, flow painter,
                      lane routes, pan/zoom view, the add-step slot and
                      drag-to-link), progress view, node menu,
                      dependency picker, edit, delegate and detail; dialogs
                      that write go through widgets/write_dialog.dart or
                      showBlockForm's onSubmit: they stay open with
                      what was typed until the write succeeds);
                      prd (desk; prd_writes.dart holds everything it writes and
                      prd_save_bar.dart says whether that is saved;
                      prd_status_moves.dart mirrors the server's status moves,
                      each a button; coach, versions: the working version's
                      card over the stack of commits + commit details,
                      revisions: text_diff.dart compares two texts, by
                      lines and then words, with a cap on the work;
                      revision_detail.dart picks the two, restore_flow.dart
                      asks and restores; export, which opens the print dialog)
  coach_agent/        the line to the coach agent's Web Worker (its source is
                      client/coach_agent/); a stub where no worker can run
  l10n/               zh-CN + en-US; en.dart and zh.dart spread the namespace
                      files each (shell, workspace, account, prd)
```

Below `Cobalt.bpNarrow` (600 px) pages change layout instead of shrinking: the
roadmap, workspace, ideas, home and revisions views stack, and the PRD page
embeds the desk column (`PrdDeskColumn(embedded: true)`, shrink-wrapped with no
scroll of its own) so the page scrolls as one
([BUG-025](../issues/2026-10-10-bug-025-phone-layouts-and-copy-found-by-the-web-walk.md)).
`client/test/scans/l10n_unread_keys_test.dart` fails when a locale key has no
reader in `lib/`, so a restyle cannot leave dead strings behind
([BUG-026](../issues/2026-10-10-bug-026-committed-versions-hid-what-they-recorded.md)).

`client/test/` mirrors `lib/` (`api/`, `chrome/`, `features/<name>/`, `l10n/`,
`session/`, `theme/`, `widgets/`), with each `_*_helpers.dart` beside the tests
that own it. `scans/` holds the tests that read source, config or assets
instead of running code, `web/` the browser-only suites, and the root the
app-level and cross-feature tests and `line_budget_test.dart`.

The custom blocks take keyboard focus and activate through `BlockFocus`, which
binds both `ActivateIntent` and `ButtonActivateIntent`: on the web Enter is the
second, and a control that handled only the first ignored Enter in a browser
([BUG-028](../issues/2026-10-10-bug-028-enter-did-not-activate-focused-blocks-on-the-web.md)).

### Coach chat

The PRD page consumes the SSE contract in
[the agent doc](./prd-coach-agent.md): deltas, stage changes, throttle
countdown (`app_throttle` / `circuit_open`). History is
`GET /api/v1/conversations/{id}/messages`. The coach sits in a window over the
page (`coach_window.dart`); the list of chats takes the coach's place under the
title bar while the coach stays mounted, so its reply goes on. The closed window
and whatever the list covers are out of the focus order. On Flutter web, Coach POST
and presence GET both use `fetch` + `ReadableStream` (dio's XHR adapter
does not emit SSE frames until the socket closes; [BUG-014](../issues/2026-08-23-bug-014-dio-web-sse-never-streams.md)).
