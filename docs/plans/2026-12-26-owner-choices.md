# 2026-12-26 — The 17 choices of the persona walk, decided and built

The owner: "make descisions on your own and close the open gaps". The choices
and gaps are the ones of the [report](../design-qa/2026-12-26-e2e-persona-pass.md).

## Decisions

| # | Choice | Decision | Why |
| --- | --- | --- | --- |
| 1 | Delete or move a PRD | Build both. The author and workspace managers may. Deleting names what goes with it; tasks stay and lose the link. A move is to a project of the same workspace, or to none. | A wrong PRD could never be removed. |
| 2 | Compare and restore versions | Build both. Restoring writes the old text as a new revision; nothing in the history is lost. | History without it only says that something changed. |
| 3 | Edit of an approved PRD | A change of title or text sends it back to draft in the same write. The save bar says so first. Commits and roadmap stay. | "Approved" must mean the text somebody read. |
| 4 | Reason for a rejection | Asked for and required on the web, optional for the CLI and MCP; the author reads it in the message and on the PRD. | A bare "rejected" does not tell what to change. |
| 5 | Role changed, removed, workspace deleted | The person gets a message, also when they are outside now. It carries the workspace's name, nothing else from inside. | They otherwise meet closed doors. |
| 6 | Requests for access from outside the workspace | No. The page keeps pointing to the workspace code. | A link would let strangers write to managers. |
| 7 | The workspace code | Only managers see it. It changes when somebody leaves, as it does when somebody is removed. | Whoever holds the code can come in. |
| 8 | Other tabs after a sign-out | With unsaved text: hide the page and ask for the password, as now. Without: go to the login page. | Keeps text, and leaves nothing on a shared screen. |
| 9 | Emailed sign-in link | The browser that asked for it remembers the page and opens it. The address is not put into the email. | No page addresses in mailboxes. |
| 10 | Open request blocks a second one for 7 days | Keep. | The person who can answer is reminded by the bell. |
| 11 | The coach offers before it writes | Keep. | It writes only when asked. |
| 12 | Main button of an empty PRD | "Start with the coach". "Request review" comes back with the first text. | Nobody reviews an empty page. |
| 13 | Language of a drafted roadmap | The language of the PRD's text; the app's when that cannot be told. | A Chinese PRD belongs to Chinese readers. |
| 14 | Print | Opens the page and the print dialog. | One step less. |
| 15 | An agent's token and an approved PRD | It may neither edit it nor change its status; it proposes instead. | With decision 3 an agent could end an approval by itself. |
| 16 | The coach opens by itself | Only where it covers nothing, as now. | It hid the main button. |
| 17 | Lock after wrong passwords | 8 per account and address, as now; 40 for a whole address. | One office shares one address. |

Kept as it is as well: a started task without a date stands under "Needs a
date", and the coach's own questions carry no mark.

## Gaps to close

- A repeated press after a lost answer makes a duplicate: creating calls carry a
  key, and the server answers a repeated key with the first result.
- Synced commits show their own date.
- One question before a branch is deleted, with what is in it.
- An open project page notices that access is gone.
- True statements about a picture are marked as unproven.
- Fast scrolling in a long chat logs an error.
- Touch targets on phones: 44 px, with language, theme and sign-out in one menu.
- Firefox, WebKit and touch were never tried.

## Steps

- [ ] Build by area on own branches: PRD life, history, people, access, roadmap,
      coach; the phone's top bar by the lead.
- [ ] Merge, all Go tests on real PostgreSQL, Flutter, worker, repo checks.
- [ ] Walk the new paths and the old ones again, in Chromium, Firefox and
      WebKit, with touch.
- [ ] Update report, changelog, architecture, usage; PR; the running app.
