# Design QA

Verbatim user design-QA feedback about how pages look and about the
frontend — what the user said, the decision or resolution each comment led
to, and the files it touched. Dated records, written for maintainers;
English only.

## Convention

- **One dated file per QA thread**, `YYYY-MM-DD-short-slug.md` — a thread is
  one sitting's worth of related comments (e.g. one page or one visual
  concern), not one comment.
- Each entry **quotes the user's comment verbatim**, records the
  decision/resolution it led to, and **lists the affected files** (with
  relative links where useful).
- Cite the resulting implementation with relative links into
  [changelogs](../changelogs/README.md) or the code; keep the standing
  record here, not the fix detail.

## Records

<!-- Entries are added here as QA threads accumulate; newest first. -->

- [2026-12-26 — Seven people walk the app](./2026-12-26-e2e-persona-pass.md)
  — the same request, second pass: whole journeys with real accounts, a real
  model, a team, keyboard, phone, CLI and MCP. 107 use cases, 227 findings in two
  rounds, what was fixed, and 17 choices for the owner
  ([use cases](./2026-12-26-e2e-persona-pass/use-cases.md),
  [findings](./2026-12-26-e2e-persona-pass/findings.md)).

- [2026-12-26 — Round 2 E2E audit (`main` @ `94091c8b`)](./2026-12-26-e2e-round-2.md)
  — 13 P0/P1/P2 fixes across embedded leaf window, double leave prompt, stuck
  PRD link modal, badge row overflow, phone top clearance, `PlanCoach`,
  `UrgentAsk`, `MyWorkDetail`, Deadlines, and Alerts.

- [2026-12-26 — Full E2E audit report (functional & visual)](./2026-12-26-e2e-audit.md)
  — `browser-use` live walkthrough across desktop, phone (`390×844`), light/dark,
  and `en-US`/`zh-CN` plus 3 research subagents. Includes the follow-up fixes,
  cross-account walkthroughs, PRD permission matrix and coverage limits.

- [2026-12-25 — Back navigation & dimmed dock on `/prd/:id`](./2026-12-25-back-nav-and-dock-focus.md)
  — "I cannot go back to last page?": added persistent top-left Back +
  Dashboard block in `AppScaffold` with parent-route fallback and fixed silent
  `LoopFocus` updates leaving `ProductDock` dimmed after cold PRD load.

- [2026-12-25 — Ideas wall confusion](./2026-12-25-ideas-wall-confusion.md)
  — "I am kind of confused here": no breadcrumb/back link or workspace name,
  duplicate Capture control, hidden idea conversion status, misleading
  `createdAt` chip, and cryptic `"No tags. No folders."` footer.

- [2026-12-25 — Dashboard redesign](./2026-12-25-dashboard-redesign.md)
  — "I feel completely lost": replaced static Commit card with live summary
  strip, Start here guidance, Recent history timeline, and enriched workspace
  cards.

- [2026-12-25 — The coach as a bubble, its rendering, pictures and search](./2026-12-25-coach-bubble-and-rendering.md)
  — "make the coach a bubble to be clicked to pop-up, move and resize, and
  close".

- [2026-12-24 — Show password toggle](./2026-12-24-show-password.md)
  — built-in visibility eye toggle on every obscured `BlockField` (login,
  register, reset password, delete account).

- [2026-12-24 — Logo concepts and "Remember me" login option](./2026-12-24-remember-me-and-logo-concepts.md)
  — generated logo options for AppBar/`AuthDoor` review and added a
  Cobalt-Neo "Remember me" toggle with `AutofillGroup` and in-memory fallback.

- [2026-12-24 — Onboarding and home screen duplicates and client views](./2026-12-24-onboarding-home-dedup.md)
  — "I noticed some duplicate elements in there": removed the 4 duplicate
  `AssemblyDiagram`s, closing brand disc, and `1:1` tags; made the hero
  responsive; added `ClientsBand`; fixed `HomeField` numeral and stretch.

- [2026-11-22 — Adding, linking and laying out steps on the Canvas](./2026-11-22-canvas-add-link-and-layout.md)
- [2026-11-22 — The full roadmap of a node inside its window](./2026-11-22-full-roadmap-in-node-windows.md)
  — "complete experiences like my own": the window holds the node's whole
  roadmap page, not a detail card.

- [2026-11-22 — Node information in movable, resizable windows](./2026-11-22-node-windows.md)
  — "a movable and sizable popup window": click a node for a floating
  window; double-click or "Open roadmap" to drill in.

- [2026-11-22 — Open a node as its person in charge sees it](./2026-11-22-open-a-node-as-its-person-in-charge.md)
  — "the view the person who's in charge": a banner with their first glance,
  Progress first, and a toggle for their own nodes.

- [2026-11-22 — Roadmap Canvas: an ordered flow of steps](./2026-11-22-roadmap-canvas-graph.md)
  — "only things in order": one level of steps ordered by dependencies,
  opening a step for the level below, with drag to pan and zoom.

- [2026-11-21 — Roadmap views: impeccable critique](./2026-11-21-roadmap-critique.md)
  — "use impeccable to review": 18/40, three P1s (Now not emphasised, a
  Later dump, a one-column Canvas), waiting on the owner's choice.
- [2026-11-21 — Roadmap bands: ragged card rows](./2026-11-21-roadmap-band-rows.md)
  — "so messed up": each band row now takes its tallest card's height, and
  compact cards drop a duplicate name line.

- [2026-11-21 — Roadmap canvas band](./2026-11-21-roadmap-canvas-band.md)
  — "the visual is problematic": a lone card sat offset in an over-tall band;
  the fold gutter, the inherited dock padding and a one-column minimap fixed.
- [2026-10-22 — Reset link choices](./2026-10-22-reset-link-choices.md)
  — the reset page offers reset-here or a code for `insideout reset-password`.
- [2026-10-07 — Block craft against the reference app](./2026-10-07-block-craft.md)
  — "optimize the frontend against the design language of the reference
  reimbursement app, keeping the cobalt blue hue family"; component layer
  ported, fidelity review 7.5/10, focus-ring gap filed. Every finding closed
  by 2026-10-10, including the 390px web walk ([BUG-025](../issues/2026-10-10-bug-025-phone-layouts-and-copy-found-by-the-web-walk.md)).
- [2026-10-06 — App icon candidates](./2026-10-06-app-icon.md)
  — user named `breakout.svg`; that mark is the installed icon.
- [2026-09-18 — Cobalt Flutter against a real API](./2026-09-18-cobalt-backend-walk.md)
  — signed-in path-URL walk on a local `/api/v1`; dock IDs and Coach send.
- [2026-09-18 — Cobalt Flutter browser walk](./2026-09-18-cobalt-flutter-walk.md)
  — light/dark × zh-CN/en-US on the six lock surfaces; no seals left.
- [2026-09-17 — Cobalt layouts accepted as references](./2026-09-17-cobalt-layouts.md)
  — Card lock pinned; 2026-09-18: accepted for Flutter + goal prompt.
- [2026-09-17 — One hue, light and dark](./2026-09-17-cobalt-shade.md)
  — not too colorful; cobalt shades; light + dark.
- [2026-09-17 — Live language (Ink & Seal retired)](./2026-09-17-live-language.md)
  — Recap cream/stamp rejected; night + cobalt + magenta next.
- [2026-09-17 — Recap (3Q) design language](./2026-09-17-3q-recap-language.md)
  — user voted 3Q; OpenDesign reference + tokens; images first.
- [2026-09-17 — Vibrant for younger audiences](./2026-09-17-vibrant-younger-audiences.md)
  — vibrant / no Ink & Seal / vote 3 / 3Q lock; Flutter waits.
- [2026-08-24 — Login form action stack](./2026-08-24-login-form-action-stack.md)
  — "so ugly"; four identical stacked red links under 登录 re-grouped into
  secondary sign-in buttons + a footer row.
- [2026-08-23 — Web first-refresh font flash](./2026-08-23-web-font-flash.md)
  — "it shows garbage characters for a second before the Chinese finally
  appears"; CanvasKit first frame gated on CJK font readiness.
- [2026-08-19 — Flutter cutover dropped Ink & Seal](./2026-08-19-restore-ink-seal.md)
  — "ditched our visual on nuxt" / "an infra migration does not mean visual
  change"; Material 3 lock reversed; tokens + AuthDoor chrome restoring on
  Flutter.
- [2026-07-27 — Auth door: login/register as a prompted floating modal](./2026-07-27-auth-door.md)
  — two comments ("ugly… the seal logo is not applied" / "make it a prompted
  floating modal with motion?") resolved by one shared `AuthDoor` dialog shell;
  implementation in the
  [auth-door changelog](../changelogs/2026-07-27-auth-door-modal.md).
