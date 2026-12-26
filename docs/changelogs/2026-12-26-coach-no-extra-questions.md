# 2026-12-26 — A correction brings no open question of the coach's own

The owner: "fix it: in one of ten corrections it added an open question nobody
asked for".

The coach was only told not to. Now code holds it
(`uninvited` in `client/coach_agent/src/harness.js`): a draft that changes a
section with text in it is refused when it has more open questions than before.
The coach drafts again without them and may ask in the chat instead. A question
still goes in when

- the person asks for one, or says they do not know something,
- they agree to an offer of the coach that named it,
- a rule needs it: a goal nobody gave a measure for,
- the section was empty when the coach began on it for this message.

Measured with the real model, English and Chinese: 1 of 10 corrections before,
0 of 18 after. All 18 changes were made. "I do not know yet from which moment we
count" still became an open question. 81 worker tests pass.
