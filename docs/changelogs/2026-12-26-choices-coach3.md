# Coach: it checks pictures by looking at them

Date: 2026-12-26

## What a user notices

- **What the coach reads from a picture is no longer doubted when it is true, and is
  marked when it is wrong.** The check of an answer could not see the picture. It let
  a third of invented statements pass, such as a wrong name or date, and now and then
  doubted a true sentence. Now the check gets the picture as well.
- **A PRD text written from a picture is plain text**, not a list of assumptions.
- **One guess no longer spoils a paragraph.** In a draft `[ASSUMPTION]` stands before
  the sentence that nobody said, on a line of its own. The person's own words beside it
  stay as they are.
- **A correction stays a correction.** "Put 2 working days into the goal" changes that and
  as a rule adds no open question: in ten later tries one was added, and said.
- **No marks on headings, on sums of an example, or on "I chose the field".**
- **Fast scrolling in a long chat logs no error**, and text can be selected over several
  messages at once, also over what the person wrote. Only what is near the window is built.

- **A correction is taken at its word.** Told "2 working days, that is what we agreed",
  the coach answered in 3 of 3 English chats on an approved PRD that nothing said so. After the fix in 0 of 10.
- **True statements about the PRD itself carry no mark**: that it is approved, that a change
  sends it back to draft, what a section said before. The check now sees these.

## Measured with the real model

The picture was a screenshot of a roadmap with three tasks, their owners, dates and states.

| | before | after |
| --- | --- | --- |
| 14 true statements about it, repeated: marked | 3 of 42 | 0 of 28 |
| 12 invented ones (wrong owner, wrong date, a budget, a cause), repeated: marked | 23 of 36 | 24 of 24 |
| 8 questions, 5 English and 3 Chinese: answers with a mark on something true | 1 of 8, then 0 of 8 | 0 of 8 |

After the change one of the 8 answers carried a mark, on a guess about what the dates
depend on. An earlier state of the fix, without the change for headings, marked 0 of 42
and 36 of 36.

Five short tasks were tried as well: a go-ahead, a correction (Chinese), a question, a
picture (Chinese) and a rejection with its reason. The points above about drafts came
from these.

## Checked

- Worker tests; Go tests on real PostgreSQL that the check gets the picture and refuses
  one that is gone; Flutter tests; a browser test that scrolls a chat of 400 messages in
  steps of 3,000 pixels: 52 errors before in the same scroll, none after.
- The numbers "before" come from the running test server. Those "after" come from this
  code inside a Go test with the same model, since the running server is older.

## Limits

- The check of an answer with pictures sends them again with each part, at most four.
  This costs input tokens. It is not charged as a message.
- The coach still marks dates it copied from a picture as an assumption now and then, by
  itself.
- Text copied over two messages has no line break between them.
