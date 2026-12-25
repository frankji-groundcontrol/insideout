# 2026-12-25 — The PRD harness

**Status:** design approved by the owner on 2026-12-25; built and measured on
`feat/prd-harness`, not merged. Results: [changelog](../changelogs/2026-12-25-prd-harness.md).

**Goal:** a person who works with the web coach ends up with a good PRD, and
that rests on code, not on the coach following its instructions. The coach also
knows what a PRD must settle in the person's industry.

**What it cannot promise:** that the idea is good or the person is right. It
promises that nothing essential is skipped in silence: each gap is asked about,
or stands in the PRD marked as open.

## The parts

| Part | What it does | Enforced by |
| --- | --- | --- |
| Fact list | what the person said, with their exact words | the server refuses a quote they never wrote |
| Missing topics | the coach sees before each reply what is still unknown | the worker adds it to each model call |
| Industry guides | what this field must settle, and what good looks like | the first draft is refused until a field is chosen; its topics then count |
| Draft gate | no section before its topics are answered, unknown to the person, or they said to go ahead | the `insideout draft` command |
| Draft checks | numbers nobody gave, "everyone", goals without a measure, vague words | the same command, with the reason |
| Reviewer | a second Pi agent with a fresh memory reads only the PRD and the facts | the worker starts it once when every section is filled; the server checks its quotes |
| Before Commit | the known facts and the open gaps, shown together | the Commit dialog |

The person decides: "write it now" opens the gate at any time, and nothing
blocks Commit.

## Decisions

- One coach agent plus one reviewer. No team of writers, no fixed stages, no
  quality score.
- The reviewer runs by itself once, then only on request; 10 reviews a day,
  not charged as messages.
- The security rules (whose data, daily limits, quotes) are on the server. The
  gate and the checks run in the worker: someone who changes them there only
  weakens their own PRD.
- Facts belong to one person and one PRD. All their chats on it share them, and
  a deleted chat takes its facts along.

## Verification

`client/coach_agent/eval/` plays 16 invented people with hidden facts against
the real server and model. It is run before the harness and after each step; a
part that does not help is dropped.

## Checklist

- [x] Test set of 16 ideas, 9 with an industry fact
- [x] Baseline of the coach without the harness
- [x] Facts and reviews: tables, routes, quote checks
- [x] Missing topics and industry guides
- [x] Draft gate and checks
- [x] Reviewer and its findings in the page
- [x] Facts and gaps in the Commit dialog
- [x] Test set again, compared with the baseline
- [x] Architecture docs, changelog
- [ ] The owner tries it; merge

## Research

- Harnesses: Anthropic on [long-running harnesses](https://www.anthropic.com/engineering/harness-design-long-running-apps)
  (agents praise their own work, so the judge is separate; each part must earn
  its place) and on [context](https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents).
  Papers: [2602.18306](https://arxiv.org/abs/2602.18306) (the best model finds a
  third of unstated needs), [2605.05828](https://arxiv.org/abs/2605.05828) (a map
  of topics helps), [2507.02858](https://arxiv.org/abs/2507.02858) (guided
  questions), [2410.21819](https://arxiv.org/abs/2410.21819) (judges prefer their
  own text).
- PRDs: [SVPG](https://www.svpg.com/wp-content/uploads/2024/07/How-To-Write-a-Good-PRD.pdf); spec-kit's
  `clarify` step (few questions, one at a time, with a recommended answer).
- Health: [FDA design controls](https://www.fda.gov/media/116762/download),
  FDA guidance on clinical decision support (January 2026), FTC health apps.
- Finance: FCA Consumer Duty (FG22/5). Biotech: 21 CFR 11.10(e), MHRA and WHO
  data integrity. Science: [FAIR for research software](https://www.nature.com/articles/s41597-022-01710-x).
- Manufacturing: [NIST SP 800-82r3](https://csrc.nist.gov/pubs/sp/800/82/r3/final), ISA-95.
- Commerce: Baymard on checkout abandonment; the European Accessibility Act.
- Children and personal data: FTC COPPA, PIPL articles 28 to 31. Public
  services: GOV.UK Service Manual. AI: EU AI Act Annex III, NIST AI RMF.
