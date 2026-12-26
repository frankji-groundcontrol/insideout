# 2026-12-26 — Seven people walk the app

> you have browser use mcp, cli and skills. please fan out subagents to figure
> out the functionality list, and elaborate different user cases. for user
> paths, please test thouroughly e2e with good report of what to improve
> functionally and visually. then improve and fix them directly

A [first audit](./2026-12-26-e2e-audit.md) answered the same request and is
merged. This is a second, independent pass over what that one named as not
covered: whole journeys with real accounts, a real model, several people at
once, the keyboard, other sizes, bad networks, the CLI and MCP.

| Part | Where |
| --- | --- |
| Functions and use cases, with results | [use-cases.md](./2026-12-26-e2e-persona-pass/use-cases.md) |
| Every finding and what became of it | [findings.md](./2026-12-26-e2e-persona-pass/findings.md) |
| What changed, by area | changelogs: [access](../changelogs/2026-12-26-e2e-access.md), [PRD desk](../changelogs/2026-12-26-e2e-desk.md), [PRD history](../changelogs/2026-12-26-e2e-history.md), [coach](../changelogs/2026-12-26-e2e-coach.md), [tasks](../changelogs/2026-12-26-e2e-task.md), [roadmap](../changelogs/2026-12-26-e2e-roadmap.md), [workspace and ideas](../changelogs/2026-12-26-e2e-workspace.md), [alerts and project page](../changelogs/2026-12-26-e2e-team.md), [frame, dialogs, bar](../changelogs/2026-12-26-e2e-shell.md) |

## How it was tested

Seven walkers, each with a browser and accounts of their own, used a release
build against a local API and a real PostgreSQL test database: newcomer, PRD
author with the coach, PRD from draft to roadmap, project owner, a team of
four, phone/keyboard/Chinese, and own agent with failures. They wrote down 107
use cases and 161 findings. Eight fixers repaired them by area. The seven walked
again on the rebuilt app: 131 were fixed, 28 were better but not right, one was
still broken, one was left on purpose, and they wrote down 66 new entries (the
hidden coach button alone is seven of them), some caused by the fixes. Three
fixers and the lead repaired those. Of all 227 entries, 214 are fixed, 12 are
better but not complete and one is left.

## What was wrong, in short

**Function**

- A double click on a dialog button closed the page too and left a white app.
- A refused save threw away what had been typed, in most dialogs.
- Two people editing the same PRD title, last section or task text: the later
  save erased the other's words without a sign.
- A link opened while signed out was forgotten after login; a reload signed out
  people without "Remember me"; another tab could still save after a sign-out.
- Snapshots and review requests left out the edit that was not saved yet.
- A member who was removed could come back with the old code, and open pages did
  not notice that access was gone.
- The coach wrote into the PRD when it was only asked something, and could spend
  minutes on a plain "yes".
- Dependencies through a sub-task could form a loop.

**Look and feel**

- The bottom bar was grey right after each load, without a reason.
- Progress, Bands and task cards disagreed about what is under way or late.
- Texts ran behind the top buttons and the bar; titles stood beside their page.
- Clicking a task showed its title four times and its details nowhere.
- English texts, dates and errors in the Chinese app; errors that named the
  wrong thing ("Invalid password" while the server was down).
- Menus, version lists and dialogs could not be used with the keyboard or a
  screen reader.

**Caused by the first round of fixes, found by the retest:** the coach button
was invisible on windows of 900 px and more, and the double click still emptied
the app with a screen reader on. Both are fixed and were looked at live.

## Decided and built afterwards

The owner: "make descisions on your own and close the open gaps". All 17
choices below and the gaps in the next list are decided and built. The answers
and reasons stand in the [plan](../plans/2026-12-26-owner-choices.md).

The rebuilt app was walked again with a real server, database and model:

| Walk | Result |
| --- | --- |
| Life of a PRD: empty, review, reject with a reason, approve, edit, compare, restore, move, print, delete | works |
| People and door: workspace code, removal, a page closed while open, one delete question, a lost answer, sign-out in another tab, emailed link, lock | works |
| Coach: asks before it ends an approval (10 of 10), keeps the PRD's language in a roadmap draft, reads a picture without a false mark | works, after two fixes below |
| Firefox, WebKit and an emulated iPhone 14: log in, add a task, write a PRD, open the coach, export | works, after one fix below |
| New dialogs at 390 px in Chinese, dark and light | nothing cut or covered |

The walk found six more faults, all fixed:

- **Nobody could log in with Safari's engine and accessibility on**: what was
  typed never reached the app ([frame](../changelogs/2026-12-26-choices-frame.md)).
- A screen reader met an empty box where the app shows text to copy: kept
  unsaved text, export, invitation links, the reset code, diagram sources.
- The page that keeps unsaved text had its icon cut by the top bar.
- "Move to a project" offered only "No project" and did not say why.
- The coach doubted a correction it had just been told ("nothing says 2 days").
- It marked true statements about the PRD's status and its earlier text.

One of ten corrections in the chat still got an open question nobody asked for.
Code [refuses that now](../changelogs/2026-12-26-coach-no-extra-questions.md):
0 of 18 afterwards. What is still open stands under [Not tested](#not-tested).

## Better, but not complete (before the decisions)

- After a save that got no answer, the app now says it may have worked, but
  lists do not reload by themselves: pressing again can still make a duplicate.
- Statements about a picture are marked as unproven less often, not never.
- An open project page notices that access was taken away only when the bell
  changes or a save is refused.
- A branch with finished work asks twice before it is deleted.
- Synced commits no longer credit whoever pressed Sync, but show no date of
  their own; the server does not store it.
- Fast scrolling of long texts could log an error of Flutter's own. Its cause is
  gone from two pages; the coach's chat still has it. Nobody sees it.
- Touch targets on phones stay at 36 px so that all buttons fit 320 px.
- The rest waits for a decision below: a reason for a rejection, comparing
  versions, telling people about role changes, an empty PRD's main button.

## The choices

New functions or rules, so they were not built in the first two rounds:

1. Delete a PRD, or move it to another project.
2. Compare two versions of a PRD, and restore an older one.
3. Should an edit of an approved PRD end the approval? Today it stays approved.
4. A reason when a PRD is rejected.
5. Tell people when their role changes, they are removed or their workspace is
   deleted. It needs a message somebody outside the workspace can read.
6. May somebody outside the workspace ask for access? Today they are told to
   ask for the workspace code.
7. Who may see the workspace code (now every member), and does it change when
   somebody leaves on their own (now it does not)?
8. After a sign-out, other tabs hide their page and ask for the password, so
   unsaved text is kept. On a shared computer, going to the login form is safer.
9. An emailed sign-in link lands on the dashboard, not on the page first wanted.
10. An unanswered request for access blocks a second one for seven days.
11. The coach now offers to write once a topic is settled, one message more than
    before.
12. The main button of an empty PRD: "Request review" with a warning, or the
    coach?
13. A roadmap drafted from a PRD follows the language of the app, not of the PRD.
14. Print opens a page to print; it could open the print dialog itself.
15. An agent's token may send an approved PRD back to review. It cannot approve.
16. The coach opens by itself only where it covers nothing, from 2048 px. On
    smaller screens its button is marked instead.
17. Eight wrong passwords lock everybody at the same internet address for 15
    minutes. An office shares one address.

## Not tested

- Real e-mail, a real GitHub repository with sync and webhooks.
- Real phones, on-screen keyboards, a real screen reader, and Safari itself
  (its engine was tried).
- About 35 of the 61 MCP tools by hand (all have the surface parity test), the
  install scripts and the admin commands.
- The daily limit and outage messages of the coach.
- The second round of fixes was not walked by all seven again. Each fix has a
  test, and the important ones were looked at in the rebuilt app.
