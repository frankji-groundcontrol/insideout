# 2026-12-25 — The PRD harness: the coach has to ask, prove and be checked

**Plan and sources:** [the PRD harness](../plans/2026-12-25-prd-harness.md).
**Scope:** the web coach. The mobile apps keep the server's coach.

## What changed

- The coach notes what the person says with their exact words. The server refuses
  a note whose words the person never wrote.
- It sees before every reply what is not settled yet. Code refuses a section while
  its topics are open. They count as settled when answered or when the person says
  they do not know; "write it now" opens every section, and so does the fifth
  message. What is open then stands in the PRD as an open question.
- It first chooses the product's field. Twelve industry guides (health, finance,
  shops, biotech, science, manufacturing, education, public services, business
  software, marketplaces, field work, AI) add what such a PRD must settle.
- Code checks each draft: numbers nobody gave, "everyone" as the user, goals
  without a measure, vague words. The coach's own ideas begin with "Proposed:".
- When every section is written, a second agent that has not seen the chat reviews
  the PRD. Its points stand above the message box, one at a time, with "Fix it"
  and "Keep as is". At most 10 reviews a day, not charged as messages.
- The Commit dialog shows what the person told the coach, what is not settled, and
  how many lines are marked open. Nothing blocks Commit.
- An answer may now be 16,000 tokens long, up from 4,096. A model that used them
  all on thinking was reported as "the coach could not answer that"; both
  providers' parsers now call it cut off.
- **A migration must run before this server starts:**
  `20261226100000_prd_harness.sql` (`prd_facts`, `prd_reviews`).

## Measured

16 invented people with facts they tell only when asked, against the real server
and model, one run each. "Got" is the share of these facts the coach learned.

| | Before | With the harness |
| --- | --- | --- |
| All facts | 69% | 90% |
| Goal and its measure | 56% | 75% |
| Out of scope | 25% | 88% |
| Biggest risk | 56% | 94% |
| Fixed limits | 44% | 81% |
| What the industry needs | 44% | 100% (9 PRDs) |
| Who it is for | 88% | 81% |
| Unmarked claims nobody made, per PRD | 5.6 | 3.4 |
| Empty sections, per PRD | 0.3 | 0 |
| Question marks in the coach's replies, per chat | 10.0 | 20.6 |
| Replies per chat | 5.6 | 5.7 |

The same model graded the PRDs, and one run varies: read small differences as
none. "Proposed:" lines do not count as invented claims.

## Known limits

- The coach asks more per reply than before. `ASK_AT_ONCE` in
  `client/coach_agent/src/harness.js` is the knob.
- Code can check that a quote is real, not that the coach understood it.
- The industry guides ask questions; they are no legal advice.
