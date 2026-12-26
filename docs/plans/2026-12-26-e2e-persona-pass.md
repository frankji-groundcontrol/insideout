# 2026-12-26 — Seven people walk the app, and what they hit gets fixed

The owner asked for a fan-out of subagents that list the functions, work out
use cases, test the user paths end to end, report what to improve functionally
and visually, and then fix it. A first pass ([audit](../design-qa/2026-12-26-e2e-audit.md))
is merged. This pass is independent and goes where that one said it did not:
whole journeys with real accounts, a real model, several people at once, other
sizes, the keyboard, bad networks, CLI and MCP.

## Steps

- [x] Seven walkers, each with an own browser and own accounts, on the test
      database: newcomer, PRD author, PRD lifecycle, project owner, team of
      four, phone/keyboard/Chinese, own agent and failures.
- [x] Fix the shared dialog first (a double click left a white page; a refused
      write lost what was typed): `showBlockModal`, `showBlockForm(onSubmit:)`.
- [ ] Fix by area, each on its own branch: access to the app, PRD desk, PRD
      history and CLI, coach, task editing, roadmap views, workspace and ideas,
      alerts and project page, shell and focus.
- [ ] Merge, all Go tests on real PostgreSQL, Flutter, worker, repo checks.
- [ ] Walk the same journeys again on the rebuilt app.
- [ ] Report in [design-qa](../design-qa/README.md), changelog, architecture, PR.

## Left to the owner

New functions and rules are listed in the report, not built: deleting a PRD,
comparing and restoring versions, whether an edit ends an approval.
