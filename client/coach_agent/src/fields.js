// What a PRD must settle in one industry and others need not. The questions come
// from the sources in docs/plans/2026-12-25-prd-harness.md; they help a person
// think and are no legal advice. A topic: [name, the question, sections it bears on].
const all = ["requirements", "constraints", "risks"];

export const FIELDS = {
  health: {
    label: "products that inform, treat or monitor patients or ill people (rosters and other staff tools of a hospital: business)",
    topics: [
      ["intendedUse", "What may the product tell or decide, and what stays with a clinician? Advice to a patient, or in an emergency, is judged much more strictly than showing a record.", ["requirements", "constraints", "nonGoals"]],
      ["harm", "What happens to a person when it is wrong, late or unavailable, and who notices?", ["risks", "requirements"]],
      ["healthData", "Whose health data is it, who may see it, and has that person agreed?", ["constraints", "requirements"]],
    ],
    good: `Name the medical condition or task, the user and the setting (ward, home, ambulance): these are the "user needs and intended use" a health product is later checked against.
Write each requirement so that a test can pass or fail it, and name the step where a person confirms.
Bad: "Warns users about allergies." Good: "Shows only what the chef confirmed for this dish today, with name and time; without a confirmation it says 'not confirmed, ask the kitchen'."`,
  },
  finance: {
    label: "payments, banking, lending, insurance, investing, accounting",
    topics: [
      ["moneyErrors", "What happens to a payment that fails halfway, arrives twice or is disputed, and who sorts it out?", ["requirements", "risks"]],
      ["approval", "Which decisions or amounts need a person, and what must be recorded about them?", ["requirements", "constraints"]],
      ["customerHarm", "Who loses out when it is wrong or misunderstood (a customer, a supplier, someone in debt), and how is it put right?", ["users", "risks", "requirements"]],
    ],
    good: `Describe the customers finely enough to say for whom the product is NOT meant.
Each money movement has one record that is never changed, only corrected by a new one; the daily totals are compared with the bank; the same request sent twice pays once.
Identity and money-laundering checks, and the reasons given for a refusal, are requirements, not footnotes.
Bad: "Fast loan decisions." Good: "The officer sees the three reasons behind a suggested refusal and decides; the applicant gets them in plain words."`,
  },
  commerce: {
    label: "online shops, orders, delivery to shoppers, returns, loyalty",
    topics: [
      ["unhappyPath", "What happens when an item is out of stock, late, damaged or sent back, and who pays?", ["requirements", "risks"]],
      ["abuse", "How could someone misuse it (returns, vouchers, fake orders), and what should stop them?", ["risks", "constraints"]],
      ["peak", "When is the busiest day, and what must still work then?", ["constraints", "requirements"]],
    ],
    good: `Shoppers leave mostly over extra costs, slow delivery, being made to open an account, a long checkout and an unclear returns policy: say which of these the product changes.
Measure a step people finish (orders completed, days to refund), not visits.
Selling online to consumers in the EU: most goods can be sent back within 14 days, and since June 2026 the shop needs a clearly visible function to withdraw from the contract. Its pages must work with a keyboard and a screen reader (very small firms are exempt).
Bad: "Make returns easy." Good: "The shopper sees the refund date before sending the parcel; refunds arrive within 4 days for 9 of 10 returns."`,
  },
  biotech: {
    label: "laboratories, samples, drug research, clinical trials, regulated quality",
    topics: [
      ["recordTrust", "Which records must stand up in an inspection: who did what, when, and what it was before a change?", ["requirements", "constraints"]],
      ["sampleTrail", "How is a sample or batch followed from arrival to disposal, and what happens when the label is lost or wrong?", ["requirements", "risks"]],
      ["instruments", "Which instruments and existing lab systems must it work with, and what is still written on paper?", ["constraints", "background"]],
    ],
    good: `Regulated records are attributable, legible, made at the time, original and accurate. In a PRD: personal logins, a time-stamped history that never hides the earlier value, and a reason for each change.
Say whether the software will need formal validation: it changes how often it can be updated.
Bad: "Track samples digitally." Good: "Every move of a sample records person, place and time; a correction keeps the old entry readable and asks why."`,
  },
  science: {
    label: "research, field studies, scientific data and software",
    topics: [
      ["reproduce", "What must someone else be able to repeat or check later: raw data, settings, versions?", ["requirements", "goals"]],
      ["dataSharing", "Who owns the data, who may use it and when, and how is it cited?", ["constraints", "requirements"]],
      ["badData", "How are wrong or missing measurements found and marked, without deleting them?", ["requirements", "risks"]],
    ],
    good: `Keep where each value came from (who, instrument, time, place, unit, version of the method) with the value itself.
Raw data is never overwritten. Use formats and names the field already has, so others can find and reuse it.
Projects end: say what happens to the data when the money or the person is gone.
Bad: "Upload field data." Good: "Each reading keeps its unit, sensor and time; a doubtful one is flagged with a reason and stays in the export."`,
  },
  manufacturing: {
    label: "factories, machines, production lines, maintenance, quality control",
    topics: [
      ["downtime", "What may never stop because of this product, and how does work go on when it is down?", ["constraints", "risks"]],
      ["readOrControl", "Does it only read from machines, or can it change something on them? Who allows a change?", ["requirements", "nonGoals", "constraints"]],
      ["shopFloor", "Which machines and systems must it connect to, how old are they, and who uses it with gloves, noise or no network?", ["constraints", "users"]],
    ],
    good: `Safety and running production come before new features. Machines last 10 to 15 years and updates wait for planned stops, often weeks ahead: say when the product can be installed and updated.
Reading from a machine and steering it are two different products. If it only reads, write that under out of scope.
Measure what the plant already measures: minutes stopped, scrap, time to repair.
Bad: "Real-time monitoring of all machines." Good: "Reads the stop signal of the 12 presses; if the network fails, the line runs on and the stops are filled in later."`,
  },
  education: {
    label: "schools, universities, learning, anything for children",
    topics: [
      ["minors", "Are any users children, how young, and who agrees on their behalf?", ["users", "constraints"]],
      ["learningGain", "What gets better for pupils or teachers, and how would a teacher see it, not only that it is used more?", ["goals", "requirements"]],
      ["classroom", "What does it fit into: lesson length, shared devices, weak internet, the school's own systems?", ["constraints", "stories"]],
    ],
    good: `The buyer (school), the user (pupil) and the one who worries (parent) are different people: say what each gets.
For young children a parent has to agree before data is collected (under 13 in the USA, under 14 in China, under 13 to 16 in the EU depending on the country); collect little and say when it is deleted.
Software that grades people or decides on admission counts as high-risk in the EU: a person must decide.
Bad: "Boost engagement." Good: "After four weeks, 7 of 10 pupils solve the fraction tasks they failed at the start."`,
  },
  publicService: {
    label: "government, city services, non-profits, benefits, permits",
    topics: [
      ["leftOut", "Who cannot use it online, and how do they get the same service?", ["users", "requirements"]],
      ["rules", "Which law or rule does it carry out, and what may an official decide freely?", ["constraints", "background"]],
      ["appeal", "How does someone learn why they were refused, and how do they object?", ["requirements", "risks"]],
    ],
    good: `People cannot choose another provider, so everybody who is entitled must be able to finish, also on an old phone, with a screen reader or with help from someone.
Measure how many finish, how long it takes, what it costs and how many need to phone.
Bad: "Digitise the application." Good: "8 of 10 applicants finish without calling; the others can apply at the counter with the same result."`,
  },
  business: {
    label: "software for companies and their staff in any industry: rosters, sales, HR, support, internal tools",
    topics: [
      ["buyer", "Who pays, who uses it, and who can say no (IT, legal, works council)?", ["users", "risks"]],
      ["roles", "Who may see and change what, and what happens when someone leaves?", ["requirements", "constraints"]],
      ["replaces", "Which tool or spreadsheet does it replace or connect to, and how does the old data move over?", ["background", "constraints", "requirements"]],
    ],
    good: `The person who buys is rarely the one who uses it daily: give each a reason.
Larger customers ask for roles, single sign-on and a record of who did what: say from which version on, or put it out of scope.
Measure work saved in a named task, not logins.
Bad: "Improve collaboration." Good: "A vendor contract gets its two approvals in 3 days instead of 9."`,
  },
  marketplace: {
    label: "bringing two sides together: tutors, lenders, rentals, gigs, sharing",
    topics: [
      ["firstSide", "Which side comes first, and why would they come while the other side is still empty?", ["background", "goals", "stories"]],
      ["trust", "Why would two strangers trust each other, and who steps in when it goes wrong?", ["requirements", "risks"]],
      ["leaving", "Why would they not simply deal directly after the first time?", ["risks", "goals"]],
    ],
    good: `Start with one place and one kind of deal, small enough that a request is usually met; the measure is requests met, not sign-ups.
Write the stories of both sides, and the one where something breaks or nobody comes.
Bad: "Connect tutors and students." Good: "In one district, 8 of 10 requests for maths help have a tutor within two days."`,
  },
  field: {
    label: "work outdoors or on the move: construction, logistics, repair, farming",
    topics: [
      ["offline", "What must work without a signal, and what happens when two people changed the same thing meanwhile?", ["requirements", "constraints", "risks"]],
      ["hands", "In what conditions is it used: gloves, rain, driving, one hand, bright sun?", ["constraints", "users"]],
      ["proof", "Who relies on what is recorded there (client, office, insurer), and what must it prove?", ["requirements", "stories"]],
    ],
    good: `People do this beside their real work: count the seconds and the taps, and say which device they already carry.
Say what is kept on the device, for how long, and what the office sees as "not sent yet".
Bad: "Mobile reporting app." Good: "The foreman finishes the daily report in 10 minutes on site without a signal; it is sent when there is one."`,
  },
  consumer: {
    label: "free time and everyday life: games, media, social apps, travel, hobbies, habits",
    topics: [
      ["comeBack", "What brings someone back a second time without being pushed, and when is it fine that they stop?", ["goals", "stories"]],
      ["firstMinute", "What does a new person get out of the first minute, before they sign up or invite anyone?", ["stories", "requirements"]],
      ["amongUsers", "What can people do to each other in it (photos, messages, strangers, children), and who can stop it?", ["risks", "requirements"]],
    ],
    good: `Nobody has to use it, and it competes with everything else on the phone: name the moment in the day when someone reaches for it.
Measure what people get done or come back for, not downloads. Say how it earns money, or that this is open.
Bad: "A fun social app for travellers." Good: "Eight of ten trips have photos from every traveller a week after coming home."`,
  },
  ai: {
    label: "added to the product's own field whenever AI writes, suggests, ranks, decides, or recognises something in photos or speech, even if the person never says AI",
    topics: [
      ["wrongAnswer", "What does a wrong answer cost, how often is it acceptable, and how would the person notice?", ["requirements", "risks", "goals"]],
      ["humanCheck", "What may it do alone, and where must a person check or undo it?", ["requirements", "constraints"]],
      ["aiData", "Which data does it read or learn from, and may it be used for that?", ["constraints", "risks"]],
    ],
    good: `Say what the AI does in one plain verb and what it never does. Describe how its answers will be checked: a set of real examples with the right answer, and how many it must get right before launch.
Say what the person sees when it is unsure. People must be told when they talk to an AI, and AI-made content may have to be marked (EU, China). AI that judges applicants, pupils, borrowers, benefit claims or health insurance is high-risk in the EU: name the person who oversees it and can overrule it.
Bad: "AI-powered summaries." Good: "Lists promises made in the call, each with the sentence it came from; the manager confirms before anything is sent."`,
  },
};

export const fieldMenu = () =>
  Object.entries(FIELDS).map(([name, x]) => `  ${name}: ${x.label}`).join("\n") + "\n  none: nothing here fits\n";
