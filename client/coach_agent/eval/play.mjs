// Plays one scenario: node eval/play.mjs ID OUT_FILE (see run.mjs).
import { writeFile } from "node:fs/promises";
import { createApi } from "../src/api.js";
import { createCoach } from "../src/coach.js";
import { account, actor, apiBase, patiently } from "./people.mjs";
import { SCENARIOS } from "./scenarios.mjs";

const TURNS = 7; // what the person says at most, with the opening
const [id, out] = process.argv.slice(2);
const scene = SCENARIOS.find((s) => s.id === id);
const zh = scene.locale === "zh-CN";

const NAMES = {
  who: "who has the problem", problem: "what goes wrong today", today: "how they manage today", whyNow: "why now", goal: "what you want to reach (it is not so today)",
  notNow: "what the first version leaves out", risk: "what worries you most", limit: "what is fixed", special: "also",
};
const knows = Object.entries(scene.facts).map(([topic, x]) => `- ${NAMES[topic] ?? topic}: ${x}`).join("\n");
const person = await actor("person", `You play a person who brings a product idea to a coach. Stay in the role. ${scene.style ?? ""}
What you know:
${knows}
Rules:
- Tell something from this list only when the coach asks about it. Never offer the rest, and never hint that there is more.
- Answer every question the coach asks, in one or two short everyday sentences, all in one message.
- Asked something that is not in the list, say you do not know. Never make up facts, names or numbers.
- If the coach suggests writing or offers to go ahead, agree.
- When the coach has written the PRD and asks nothing, answer only: DONE
- Write in ${zh ? "Simplified Chinese" : "English"}. Write only what the person says.`);

const { getToken, conversationId, prdId } = await account("author", scene.title);
const api = createApi({ apiBase, getToken });
let web = 0; // searches and pages read
const newCoach = () => createCoach({ api, apiBase, getToken, conversationId, prdId, locale: scene.locale, emit: (e) => (web += e.what === "web") });
const coach = await newCoach();
const spoken = async () => (await api("GET", `/conversations/${conversationId}/messages`))
  .filter((m) => m.content && (m.role === "user" || m.role === "assistant"));

let reviewSeconds = 0;
async function review() {
  const started = Date.now();
  await coach.reviewFirst().catch((e) => console.error(`${id}: review: ${e.message}`));
  reviewSeconds += (Date.now() - started) / 1000;
}

let say = scene.opening;
let turns = 0;
let seconds = 0;
for (; turns < TURNS; ) {
  const started = Date.now();
  await patiently(() => coach.prompt(say));
  await coach.compact();
  turns++;
  seconds += (Date.now() - started) / 1000;
  await review(); // the app starts it after every reply
  const said = await spoken();
  const reply = said.slice(said.findLastIndex((m) => m.role === "user") + 1).map((m) => m.content).join("\n\n");
  if (turns === TURNS) break;
  if (turns === TURNS - 1) say = zh ? "就按现在知道的，把完整的一版写出来吧。" : "Please write the full version now, with what you know.";
  else say = await person(reply);
  if (/^\W*DONE\W*$/.test(say)) break;
}

const { findings, reviewed, facts: noted } = await api("GET", `/prds/${prdId}/coaching`);
const { sections } = await api("GET", `/prds/${prdId}`);
const chat = (await spoken()).map(({ role, content }) => ({ role, content }));
await writeFile(out, JSON.stringify({ id, findings, reviewed, noted, web, reviewSeconds, turns, seconds, chat, sections }, null, 2));
process.exit(0);
