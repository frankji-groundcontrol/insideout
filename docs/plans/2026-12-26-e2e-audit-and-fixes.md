# 2026-12-26 — Full E2E audit, report & direct fixes

User request: map the functionality list and user cases via parallel subagents,
test user paths thoroughly E2E with `browser-use` MCP/CLI/skills, write a clear
report of functional and visual improvements, then fix them directly.

## Checklist

- [x] Fan out 3 research subagents across Auth/Dashboard/Workspace, PRD/Coach/Versions, and Project/Roadmap/Task Management.
- [x] Verify live services (`27173`, `27180`) and the demo seed.
- [x] Run live E2E browser walkthroughs across:
  - [x] Landing, Auth (incl. Login ↔ Register switch bug!), Theme/Locale, Narrow `390×844`
  - [x] Dashboard (Summary strip, My Work, Deadlines, Alerts bell, Start here, Workspaces, Recent history)
  - [x] Workspace board, Settings (timezone/roles/invite), Ideas wall
  - [x] PRD desk, Coach bubble/chat, Revisions, Versions stack, Audience view, Export
  - [x] Project Evidence, Roadmap (Progress/Bands/Canvas/Mine), Node dialogs, Page Access, Alerts
- [x] Capture screenshots and console/network errors for visual + functional verification.
- [x] Write full report artifact / QA record (`docs/design-qa/2026-12-26-e2e-audit.md`).
- [x] Fix verified high/medium functional & visual issues directly with TDD/focused tests.
- [x] Run `flutter analyze`, full `flutter test`, and rebuild/redeploy live service (`scripts/service.sh install`).
- [x] Re-verify fixed flows live in `browser-use`, record changelog, and update `docs/plans/README.md`.

## Verification targets

- Real Chromium E2E checks via `browser-use` MCP against `http://127.0.0.1:27173`.
- Analyzer + targeted/full test suites green for every changed file.
- `check-redaction.sh` clean; no `.env`/`.omc/` committed.

## Follow-up pass

- [x] Review the remaining findings against actual access rules, routes and list contracts.
- [x] Fix admin invitation paging and expiry, board actions and icon labels.
- [x] Fix project access, evidence and dependency lists, inherited owners and roadmap coach links. Verify project reloads after writes.
- [x] Correct the two unexpected 500 responses on PRD commit. Prove a viewer gets 403, a hidden page 404, and a workspace admin can commit without gaining standalone snapshots.
- [x] Align version actions, conversation checks, export rendering and audience language with their contracts.
- [x] Exercise realistic journeys with disposable data and check desktop and phone layouts on the rebuilt app.
- [x] Run Flutter, server, worker and live stream checks. Back up the local database, rebuild the local service, and verify migration and browser entry points.
- [x] Document actual coverage and limits. Check links, whitespace and redaction.

## Engineering review

Three feature reviews traced controls to their API and store checks. Preserve
the author/admin write rules and English API defaults. Page the invitation
and dependency lists locally where the API already returns every item.
Check the inherited owner before offering an urgent request. Keep the existing
subtree context for coach calls and scope what the person sees as well.
Use real PostgreSQL and local test accounts for writes.

The live reader commit returned 500. A database test reproduced it and found
that a manager could not save the revision required by a commit either. The
original plan covered UI gates only. The revised design checks read access
if the locking query returns no row and allows an admin revision only with that admin's
matching commit inside the same transaction. Exercise the policy in the
isolated cluster before updating the local service.

## Publication

The split review found no new route dependency. The existing server ignores
the optional language parameter, and task checks already accept a root.
Land the API and migration first so admin commits and localized exports work
as soon as the client ships. Keep both branches based on `main` and check
the combined tree for conflicts.

- [x] Review the API, client, worker and documentation boundaries.
- [x] Publish the server changes for review (#77).
- [x] Publish the client PR against `main` with its own tests and documentation (#78).
- [x] Review both PRs and land the server changes first (#77).
- [x] Reproduce the deadline shift on reopening the picker, preserve the displayed day, then verify the client and combined tree.

Review found that the picker converted the stored timestamp to local time.
It now uses the same calendar day as the label and save comparison, even
outside the default window. The picker tests passed on both sides of UTC.

## Result

The [journeys and limits](../design-qa/2026-12-26-e2e-audit.md)
and [verification record](../changelogs/2026-12-26-e2e-audit-fixes.md)
cover both passes. The local service is updated, with its migration verified.
