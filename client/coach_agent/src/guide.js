// What a good PRD needs in any field: the topics to settle and how to write each
// section. fields.js adds what single industries need.

/** [name, the question behind it, the sections that rest on it] */
export const TOPICS = [
  ["who", "Which specific group has this problem? One group first, never everyone.", ["users", "stories", "requirements"]],
  ["problem", "What goes wrong for them, how often, and what does it cost them?", ["background", "stories", "requirements"]],
  ["today", "How do they manage today, and where does that fall short?", ["background"]],
  ["goal", "How would they know in a few months that it worked? A number, a date, or something they could count.", ["goals"]],
  ["risk", "What could make this fail or hurt someone?", ["risks"]],
  ["limit", "What is fixed already: deadline, budget, rules, devices, existing systems? And which personal data does it hold, if any, and who may see it?", ["constraints", "requirements"]],
  ["notNow", "What should the first version leave out?", ["nonGoals"]],
  ["whyNow", "Why now? What changes, or what happens if nobody does it?", ["background"]],
];

/** How to write each section, shown when it is about to be written. */
export const GUIDES = {
  background: `What goes wrong today, for whom, how they manage, and why now. The problem, not the product.
Bad: "There is no modern app for shift swaps." Good: "A nurse who falls ill at night finds no cover, so the ward runs one person short."`,
  users: `One specific group first, with the situation they are in. Then who else is affected, and who it is not for.
Bad: "Teachers, students and parents." Good: "Teachers in rural primary schools who share one laptop per class."`,
  goals: `One to three results for the user or the business, each with a measure: from what to what, by when; what they want has to differ from what they have today. Not features. If a number is unknown, write OPEN QUESTION: and how to find it out.
Bad: "Launch the app and improve efficiency." Good: "Uncovered shifts drop from 14 a month to under 5."`,
  nonGoals: `What a reader might expect and will not get in this version, each with the reason or "later".
Bad: "Bugs." Good: "Payroll stays as it is: changing it needs the merged roster first."`,
  stories: `Two to five situations the person told you about, the most important first: who, when, what they want to get done, and why. One you thought of, such as what happens when it goes wrong, begins "Proposed:".
Bad: "As a user I want a button." Good: "When I fall ill at night, I want to ask everyone qualified at once, so that I need not phone for an hour."`,
  requirements: `The musts alone must let one person go through the first story from start to end, and one says what they see when its main step fails. What the person did not ask for begins "Proposed must:" or "Proposed should:".
What must be true, not how to build it. One checkable thing per line, marked must / should / later, each serving a story. Say how one would check the musts.
Bad: "The system should be fast and use Redis." Good: "Must: a swap that breaks the 11 hour rest rule cannot be confirmed; the nurse sees why. Check: try one with 9 hours in between."`,
  constraints: `What is fixed and cannot be designed away: law, budget, dates, devices, existing systems, people. Name the law, contract or system behind each, if known.
If it holds data about people: which, who may see it, when it is deleted; what is unknown is an OPEN QUESTION.
Bad: "Must be secure." Good: "Recordings may not leave the EU (client contracts)."`,
  risks: `What could make it fail, most dangerous first: nobody wants it, they cannot use it, it harms someone, it cannot be built or run. For each: how one would notice early, and what to do; that is your idea unless they said it, so it begins "Proposed:".
Bad: "Delays." Good: "Head nurses may refuse to give up control. Proposed: ask three of them before building."`,
};
