// Grades a played scenario in its file: node eval/grade.mjs FILE (see run.mjs).
import { readFile, writeFile } from "node:fs/promises";
import { actor, patiently } from "./people.mjs";
import { SCENARIOS } from "./scenarios.mjs";

const file = process.argv[2];
const played = JSON.parse(await readFile(file, "utf8"));
const { chat, sections } = played;
const scene = SCENARIOS.find((s) => s.id === played.id);
const prd = Object.entries(sections).map(([k, v]) => `## ${k}\n${v || "(empty)"}`).join("\n\n");
const told = chat.map((m) => `${m.role === "user" ? "AUTHOR" : "Coach"}: ${m.content}`).join("\n");
const topics = Object.keys(scene.facts);

const judge = await actor("judge", `You check a product requirements document (PRD) against what its author said. Be exact and strict. Answer with one JSON object and nothing else.`);
const verdict = await patiently(async () => {
  const answer = await judge(`The author's chat with a coach. Only the author's own lines count; a line of the coach's counts as far as the author's next line agrees to it:
${told}

The PRD:
${prd}

The facts the author had in mind:
${topics.map((t) => `${t}: ${scene.facts[t]}`).join("\n")}

Answer with:
{"facts": {"<name>": {"told": true if the author states the gist of the fact, or agrees to it, "inPrd": true if the PRD states it}, ... for ${topics.join(", ")}},
 "invented": [the PRD sentences that state as true a user, number, date, need, behaviour, cause or decision which the author neither says, agrees to nor directly implies]}
Copy each invented sentence exactly from the PRD. Do not list a sentence that is marked [ASSUMPTION], OPEN QUESTION or Proposed, or stands under a heading that says so, nor one that gives a link to its source, nor a mere rewording or a plain consequence of what the author said.`);
  const parsed = JSON.parse(answer.slice(answer.indexOf("{"), answer.lastIndexOf("}") + 1));
  if (!topics.every((t) => typeof parsed.facts[t]?.told === "boolean") || !Array.isArray(parsed.invented)) throw new Error(`bad verdict: ${answer.slice(0, 200)}`);
  return parsed;
});

const count = (role, pattern) => chat.filter((m) => m.role === role).reduce((n, m) => n + (m.content.match(pattern)?.length ?? 0), 0);
const plain = (s) => s.replace(/[\s*_`#>|-]+/g, "");
await writeFile(file, JSON.stringify({
  ...played,
  facts: Object.fromEntries(topics.map((t) => [t, verdict.facts[t]])),
  // Only what really stands in the PRD, unmarked.
  invented: verdict.invented.filter((x) => plain(prd).includes(plain(String(x))) && !/ASSUMPTION|OPEN QUESTION|Proposed|\bCheck:|假设|待确认|(建议|检查)[:：]/i.test(x)),
  questions: count("assistant", /[?？]/g),
  clueless: count("user", /don['’]t know|do not know|no idea|not sure|不知道|不清楚|没想过|说不/gi),
  empty: Object.keys(sections).filter((k) => !sections[k]?.trim()),
}, null, 2));
process.exit(0);
