# 2026-12-26 — PRD history: compare, restore, print

Decisions 2 and 14 of [the owner's choices](../plans/2026-12-26-owner-choices.md).

- **Compare.** The revision history shows what changed: the chosen revision against the
  one before it, against any other, or against the text now. Removed and added lines carry
  a sign and a word, the changed words are struck through or underlined, and a screen
  reader hears which words they are. "Just the text" shows the revision as before, and is
  what "Read the text of this version" opens. In a very long text whole lines are marked in
  place of words, and the page says so.
- **Restore.** Whoever may edit the PRD can bring back a revision, after a question. The
  text it replaces is saved as a revision first, unless one holds it already. A PRD saved
  by somebody else in the same moment is not touched. A restore counts as an edit, so it
  follows the rule for approved PRDs. Also `insideout restore <prd> <revision>` and the MCP
  tool `restore`; an agent token is refused while the PRD is approved.
- **Revisions keep the title.** Those saved before today have none; restoring one leaves
  the title as it is.
- **Print** opens the page and the browser's print dialog.

Migration `20270106110000_prd_restore.sql`: two columns and one policy on `prd_revisions`.

Checked: Go tests on real PostgreSQL (store, API, CLI, MCP), Flutter tests, pictures of the
page in both themes and at phone width. That a page from a blob address prints when it has
loaded was tried in Chromium, Firefox and WebKit with a stand-in page and a stand-in for
the dialog. Not checked: the running app in a browser.
