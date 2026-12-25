# 2026-12-25 — A better coach, with web search

**Status:** merged on 2026-12-25. Results:
[changelog](../changelogs/2026-12-25-perfect-coach.md).

**Goal:** find and mend the weak points of the [PRD harness](./2026-12-25-prd-harness.md),
and let the coach look things up on the web.

## How the weak points were found

Agents audited the harness from different sides: the gate, the drafts, the talk,
the industry guides, the server and the page. A second pass tried to refute each
finding. 46 held. The test set was then played again, and its results led to two
more changes: the proof behind every line, and waiting for a busy server.

## Decisions

- **Search** uses the Search and Fetch API of DeepSeek with the key that is there.
  The `web_search` tool of its Responses API was tried first: it did not search,
  and answered with invented sources.
- **Only pages a search found or the person gave are opened.** A page could
  otherwise tell the coach to carry the chat out in an address.
- **A plain line needs the person's words** (the owner: "there cannot be invented
  answers"). Counting shared words was tried first and was wrong two times in
  three, so a second agent finds the words and code looks them up.
- **The person sees the words.** A model decides whether words carry a line, so it
  can be wrong. So the words are shown to the person who said them.
- **One judge that thinks, for drafts.** Tried against 20 known inventions and 29
  true lines: a second judge found nothing more; quick judges without thinking,
  alone or voting, missed some and doubted half of the true lines.
- **A quick check for the chat.** Without thinking it found all 24 planted
  inventions, marked 4 of 151 ordinary sentences and takes a second.
- **Answers are checked before they are shown**, so they no longer stream.
- Unchanged: one coach and one reviewer, no quality score, 100 messages and 10
  reviews a day, nothing blocks Commit, the mobile apps keep the server's coach.

## Checklist

- [x] Audit, and a second pass on its findings
- [x] Fixes in the gate, the checks, the guides, the reviewer, the page and the server
- [x] Web search
- [x] A fairer grading of the test set; the old version graded again with it
- [x] Test set with the new version, again after the proof and the check of the chat
- [x] The page in a real browser (Chromium; English, Chinese, small window)
- [x] Architecture docs, changelog
- [x] The owner decides on the merge
