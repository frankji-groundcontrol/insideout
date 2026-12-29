# Plans and task board

This is the authoritative status board for concurrent repository work. Update
the table whenever a task starts, changes state, becomes blocked, or reaches a
checkpoint. Each linked plan owns its detailed checklist and decisions;
`docs/HANDOFF.md` only explains how the next agent should resume.

## Current board

| Priority | Task | Status | Next action | Blocker / note |
| --- | --- | --- | --- | --- |
| P0 | [Roadmap, Bookmarks & Alerts UX — Full P0 + P1](./2026-12-29-roadmap-ux-p0-p1.md) | **Finished** — all review fixes applied through migration `20270108140000` (exact urgent reopen tracking & charge reconciliation, `subscription_id` guard, full erasure/membership lock ordering, SSE-during-write race, embedded `Mine` delete, `409 notice_changed`); Go & Flutter suites, redaction, and live `0.0.0.0` stack verified; seeded `Onboarding Revamp` tree kept live ([changelog](../changelogs/2026-12-29-roadmap-ux-p0-p1.md)). | Draft PR approved by `backend`; awaiting final green light. | None. |
| P0 | [Multirole review 4 + remediation handoff](./2026-10-18-multirole-4.md) | **Waves 0 to 4b on origin/main** — review delivered 2026-10-18 (145 findings; [report](../review/2026-10-18-multirole-4/README.md)); waves 0–4 at `e6a3d14`, wave 4b and the adopted decisions pushed 2026-11-21 at `4d186da9` ([sync record](../changelogs/2026-11-21-wave-4b-sync-and-push.md)). | Watch the first CI runs on `4d186da9`: `security` is red on [govulncheck toolchain findings](../issues/2026-11-21-govulncheck-go-toolchain.md). Operator consoles stay the owner's ([adopted settings](../issues/2026-10-20-rv4-decisions-adopted.md)). | Before the first deploy, confirm the hosted `DATABASE_URL` is the app role, set `INSIDEOUT_TRUSTED_PROXY_HOPS=1`, and inspect the hosted app role for migration `20261018200000`. |
| P1 | [Roadmap bookmarks & branch-first navigation](./2026-12-29-roadmap-bookmarks.md) | **Merged** (`1cae9bfa`, PR #85) — personal node bookmarks, `followed_update` subtree alerts, branch-first click (superseded by the P0+P1 UX plan above). | Archive to `index/2026-12.md` after P0+P1 lands. | None. |
| P1 | [Round 2 E2E audit & bug fixes (`94091c8b`)](./2026-12-26-e2e-round-2.md) | **Finished** — 13 verified P0/P1/P2 fixes across embedded leaf window, double leave prompt, stuck PRD link modal, badge overflow, phone top clearance, `PlanCoach`, `UrgentAsk`, `MyWorkDetail`, Deadlines, and Alerts; tests + redaction + `service.sh install` + live re-check passed ([report](../design-qa/2026-12-26-e2e-round-2.md), [changelog](../changelogs/2026-12-26-e2e-round-2-fixes.md)). | Owner reviews live app and commits/PRs when ready. | None. |
| P1 | [Task management: My Work, permissions, deadlines, alerts](./2026-12-26-task-management.md) | **Built**: My Work (#62), permissions ([rule](../changelogs/2026-12-26-page-access.md), [pages](../changelogs/2026-12-26-page-access-pages.md)), [tasks linked to PRD sections](../changelogs/2026-12-26-task-prd-links.md), and deadlines ([rules](../changelogs/2026-12-26-agreed-deadlines.md), [pages](../changelogs/2026-12-26-deadline-pages.md)), [the roadmap check](../changelogs/2026-12-26-roadmap-check.md), [change lists](../changelogs/2026-12-26-roadmap-change-lists.md), [the coach on the roadmap](../changelogs/2026-12-26-coach-on-roadmap.md), [the smaller limits](../changelogs/2026-12-26-task-small-limits.md), [alerts and the bell](../changelogs/2026-12-26-alerts.md), [the limits hardened](../changelogs/2026-12-26-harden-limits.md). | Owner tries it; then archive. | None. |
| P1 | [The coach runs as a Pi agent in the user's browser](./2026-12-24-coach-browser-agent.md) | **In flight** — slice 1 of 4 is merged (#54); slice 2 (the agent in the page) is merged (#55) ([changelog](../changelogs/2026-12-25-browser-coach-panel.md)). | The owner tries slice 2; the new migrations must run before a server starts. Then slice 3, roadmap changes with confirmation. | None. |
| P1 | [A better coach, with web search](./2026-12-25-perfect-coach.md) | **Merged** (#58) ([changelog](../changelogs/2026-12-25-perfect-coach.md)). | The owner tries it. | None. |
| P1 | [The PRD harness](./2026-12-25-prd-harness.md) | **Merged** (#57) ([changelog](../changelogs/2026-12-25-prd-harness.md)). | The owner tries it. | None. |
| P1 | [Ideas wall & Coach chat UX polish](./2026-12-25-ideas-and-coach-ux.md) | **Finished** — Coach intro/role separation and Ideas wall breadcrumb/status/copy polish verified 2026-12-25 ([changelog](../changelogs/2026-12-25-ideas-and-coach-ux.md)). | Owner tries it; then archive. | None. |
| P1 | [Dashboard redesign](./2026-12-25-dashboard-redesign.md) | **Finished** — live summary strip, Start here guidance, Recent history timeline, and enriched workspace cards verified 2026-12-25 ([changelog](../changelogs/2026-12-25-dashboard-redesign.md)). | Owner tries it; then archive. | None. |
| P1 | [Onboarding and home screen duplicate elements & responsive layout](./2026-12-24-onboarding-home-dedup.md) | **Finished** — duplicate landing elements removed, responsive hero and `ClientsBand` added, `HomeField` Commit numeral pinned to `03` and stretch removed; verified 2026-12-24 ([changelog](../changelogs/2026-12-24-onboarding-home-dedup.md)). | Commit when ready; follow-up items (4- vs 5-step copy alignment, `ProductDock` paired routes) await owner choice. | Duplicate New project action fixed in the [E2E pass](./2026-12-26-e2e-audit-and-fixes.md). |
| P1 | [Product promise slices (nine PRODUCT.md promises the product does not yet keep)](../issues/2026-10-11-product-promise-gaps.md) | **Pending** — nine slices recorded 2026-10-11, none started; the enumeration carries the recommended order | Take slice 1, [Product Branch, Merge and the Decision Log](../issues/2026-10-11-product-branch-merge-decision-log.md) (the keystone); open a dated plan on this board before editing. | Product scope, not defects: the owner sets priority. Each slice record carries the verbatim promise, today's tree state and a bounded fix prompt. |

**Status meanings:** In flight = active work; Pending = not started; Finished
= recorded scope and verification complete in the local worktree; Completed =
a checkpoint commit exists; Blocked = work cannot safely progress. Because
several tasks share documentation files, do not use `git add .`; review and
stage the appropriate hunks for one task at a time.

Unscheduled limitations and debt stay in [`docs/TODO.md`](../TODO.md) and
[`docs/issues/`](../issues/README.md). Promote one to this board when it is
selected for work; backlog is not in-flight work.

## Finished work

The board holds only In flight, Pending and Blocked rows (and a row whose
next action is still open). When a row reaches Finished, Completed, Fixed,
Closed, Delivered or Superseded, move it verbatim to the month file for its
plan's date under [`index/`](./index/README.md), adding one `../` to its
relative links: [December 2026](./index/2026-12.md),
[November 2026](./index/2026-11.md),
[October 2026](./index/2026-10.md), [September 2026](./index/2026-09.md),
[August 2026](./index/2026-08.md), [July 2026](./index/2026-07.md).
