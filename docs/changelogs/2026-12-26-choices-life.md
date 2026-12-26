# 2026-12-26: a PRD from the first word to its end

Decisions 1, 3, 4, 12, 13 and 15 of
[the owner's choices](../plans/2026-12-26-owner-choices.md).

## What changed

- **Delete a PRD.** Its author and the workspace's admins find it last in the
  More menu. The question names the PRD and counts what goes: chats, revisions,
  commits and the links from tasks. The tasks stay, and the idea can be
  converted again. You land on the workspace page, where the PRD was listed.
- **Move a PRD** to another project of the workspace or to none, by the same
  people, with edit access to the target. A PRD that a restricted project kept
  hidden stays hidden after the move, and the page says so. Tasks keep their
  link, also from another project.
- **A change ends an approval.** Saving a new title or section sets an approved
  PRD back to draft, in the same write. Saving the same text does not. The save
  bar says it beforehand, and the coach asks before it writes.
- **Agents leave an approved PRD alone.** An agent token can neither edit it nor
  change its status (403 `prd_approved`) and is told to file a proposal.
- **Reject asks why.** The author reads the reason in the alert and on the PRD,
  until it goes to review again. Up to 500 characters; optional in the API and
  the CLI (`prd update --status rejected --reason`).
- **An empty PRD** has "Start with the coach" as its main button. Request review
  comes with the first word.
- **The roadmap draft** is in the language of the PRD's text, whatever language
  the app is in.
- **CLI and MCP:** `prd move`, `prd delete --yes`, and the tool `prd_move`. No
  tool deletes a PRD, since an agent token may not delete.

Fixed on the way: `agent-context` had left out the project's PRD since pages got
their own access (the query read one column more than the code took).

## How it was checked

Go tests on real PostgreSQL for each rule (`store/prd_life_test.go`,
`api/prd_life_test.go`), widget tests of the page (`prd_life_test.dart`), and the
real coach worker against its stand-in server (`coach.test.mjs`). Not checked:
the pages in a browser, and the coach's question with a live model.

Migration: `20270106100000_prd_life.sql` (the reason, the delete policy, the
count, the freed idea).
