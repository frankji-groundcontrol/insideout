# 2026-12-25 — A better coach, with web search

**Plan:** [a better coach](../plans/2026-12-25-perfect-coach.md).
**Scope:** the web coach. The mobile apps keep the server's coach.

## What changed

**Web search**

- The coach can search the web and read pages, for example for a law, a standard
  or a product that exists already. It gives the link, and a number from the web
  stands in a PRD only beside the link to the page that says it.
- It works when the server uses DeepSeek, with the same key. With another provider
  the coach says that it cannot search.
- At most 10 searches or pages per message. They do not count as messages;
  DeepSeek bills them.

**What the coach writes**

- **No plain line without the person's words behind it.** A second agent has to
  copy the words that carry each line of a draft, and code looks up that they
  exist. A line without them goes back to the coach once; after that the code
  itself marks it `[ASSUMPTION]`. A draft that cannot be checked is not written.
- **"Your words" under each change** shows, line by line, what the person said that
  the coach relied on. The server checks that they really said it.
- **Answers in the chat are checked, too**, before they appear. The code puts
  *(I have nothing to back this up)* behind a made-up fact, an unknown link or work
  the coach only claims to have done. The text no longer runs in word by word;
  the page says "Checking" instead.
- A "yes" counts as the person's word for what the coach had just proposed, and
  for nothing else.
- "I do not know" is noted only when the person said so.
- Numbers are recognised as digits, words and Chinese; a mark in the middle of a
  line no longer excuses what stands before it.
- A 13th industry guide, consumer and leisure apps. Legal facts in the others
  were corrected.
- When the person is in a hurry, the coach asks one question, not three. "Just
  write it" no longer counts as an answer to every topic.
- "We" or a department in the first line is asked about once: who exactly?

**The review**

- The page says when a review starts, finds nothing or fails.
- What the person answered with "Keep as is" is not raised again.
- "Fix it" keeps the point open until the coach has answered. The closed bubble
  shows that points are waiting.
- The Commit dialog shows how many are open.

**Reliability**

- An answer no longer breaks off in the middle when the server is busy: the coach
  waits for a free place and goes on.
- Deleting a chat also deletes the text of the reviews made from it.
- **Two migrations must run before this server starts:**
  `20261227100000_prd_review_text.sql` and `20261227110000_prd_write_proof.sql`.

## Measured

18 invented people with facts they tell only when asked, against the real server
and model. "Before" is the merged harness, graded again with the fairer grading
used for "after", so its figures differ from the
[harness's own record](./2026-12-25-prd-harness.md).

| | Before | After |
| --- | --- | --- |
| Unmarked claims nobody made, all PRDs | 54 | 1 |
| The same, per PRD | 3.0 | 0.1 |
| Questions the coach asks, per chat | 21.9 | 15.4 |
| Facts the coach got | 97% | 95% |
| Who it is for | 94% | 94% |
| Fixed limits | 89% | 94% |
| Empty sections, per PRD | 0 | 0 |
| Seconds per reply | 9 | 21 |

One run each. The same version without the proof behind each line had 23 unmarked
claims. In the new PRDs the code marked 62 of 587 lines as assumptions, and 29
sentences in 100 replies. The same model wrote, checked and graded: it may miss
the same thing three times, and small differences mean nothing.

## Known limits

- The server runs 4 model calls at once (`INSIDEOUT_AI_MAX_CONCURRENT`). Every
  step of an answer is one, so several people at the same time wait for each other.
- Replies take about 12 seconds longer than before, and a whole PRD in one go took
  90 seconds: the checks run before anything is shown.
- Some marks in the chat are petty, for example behind a question that only
  supposes something.
- Rarely the provider takes minutes for one call: 4 of 3,043 took longer than two.
- Names and confidential details are kept out of searches by the coach's
  instructions, not by code.
- Whether the quoted words really carry a line, and whether a sentence in the chat
  is made up, is a model's judgement; code only checks that the words exist. The
  person can compare them under "Your words".
