// Plays and grades one scenario: node eval/play.mjs ID OUT_FILE (see run.mjs).
import { writeFile } from "node:fs/promises";
import { Agent, streamProxy } from "@earendil-works/pi-agent-core";
import { createApi } from "../src/api.js";
import { createCoach } from "../src/coach.js";
import { textOf } from "../src/context.js";
import { SCENARIOS } from "./scenarios.mjs";

const TURNS = 7; // what the person says at most, with the opening
const apiBase = `${process.env.API}/api/v1`;
if (!/^http:\/\/127\.0\.0\.1:\d+\/api\/v1$/.test(apiBase)) throw new Error("API must be a test server on 127.0.0.1");
const [id, out] = process.argv.slice(2);
const scene = SCENARIOS.find((s) => s.id === id);
const zh = scene.locale === "zh-CN";

/** A new account with a PRD made from an idea, as the app makes one. */
async function account(role, title) {
  const email = `eval-${role}-${crypto.randomUUID()}@example.test`;
  const anyone = createApi({ apiBase, getToken: async () => "" });
  const { accessToken } = await anyone("POST", "/auth/register", { email, password: crypto.randomUUID(), username: role });
  const person = createApi({ apiBase, getToken: async () => accessToken });
  const ws = await person("POST", "/workspaces", { title: "Eval" });
  const idea = await person("POST", `/workspaces/${ws.id}/ideas`, { title, content: "" });
  const made = await person("POST", `/ideas/${idea.id}/convert`, {});
  const prdId = made.prdId ?? made.prd?.id ?? made.id;
  let agent = { expiresAt: 0 };
  const getToken = async () => {
    if (!(Date.parse(agent.expiresAt) - Date.now() > 60_000)) agent = await person("POST", "/agent/token", {});
    return agent.accessToken ?? agent.token;
  };
  const conversationId = made.conversationId ?? (await person("POST", `/prds/${prdId}/conversation`, {})).id;
  return { person, getToken, conversationId, prdId };
}

/** The same model without tools, playing someone else. */
async function actor(role, systemPrompt) {
  const { getToken, conversationId } = await account(role, role);
  const agent = new Agent({
    initialState: { systemPrompt, messages: [], tools: [], model: { id: "server", name: "server", api: "openai-responses", provider: "insideout", input: ["text"], cost: {}, contextWindow: 1e5, maxTokens: 4e3 } },
    streamFn: async (m, c, o) => streamProxy(m, c, { ...o, authToken: await getToken(), proxyUrl: `${apiBase}/conversations/${conversationId}` }),
  });
  return (text) => patiently(async () => {
    const before = agent.state.messages.length;
    await agent.prompt(text);
    const said = textOf(agent.state.messages.at(-1)).trim();
    if (!agent.state.errorMessage && said) return said;
    agent.state.messages = agent.state.messages.slice(0, before);
    throw new Error(agent.state.errorMessage || `the ${role} said nothing`);
  });
}

async function patiently(work) {
  for (let left = 4; ; left--) {
    try {
      return await work();
    } catch (e) {
      console.error(`${id}: ${e.message}`);
      if (!left) throw e;
      await new Promise((ok) => setTimeout(ok, 15_000)); // the limit is per minute
    }
  }
}

const knows = Object.values(scene.facts).map((x) => `- ${x}`).join("\n");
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
const newCoach = () => createCoach({ api, apiBase, getToken, conversationId, prdId, locale: scene.locale, emit: () => {} });
const coach = await newCoach();
const spoken = async () => (await api("GET", `/conversations/${conversationId}/messages`))
  .filter((m) => m.content && (m.role === "user" || m.role === "assistant"));

let say = scene.opening;
let turns = 0;
let seconds = 0;
for (; turns < TURNS; ) {
  const started = Date.now();
  await patiently(() => coach.prompt(say));
  await coach.compact();
  turns++;
  seconds += (Date.now() - started) / 1000;
  const said = await spoken();
  const reply = said.slice(said.findLastIndex((m) => m.role === "user") + 1).map((m) => m.content).join("\n\n");
  if (turns === TURNS) break;
  if (turns === TURNS - 1) say = zh ? "就按现在知道的，把完整的一版写出来吧。" : "Please write the full version now, with what you know.";
  else say = await person(reply);
  if (/^\W*DONE\W*$/.test(say)) break;
}

const started = Date.now();
await patiently(() => coach.reviewFirst());
const reviewSeconds = (Date.now() - started) / 1000;
const { findings, facts: noted } = await api("GET", `/prds/${prdId}/coaching`);
const chat = await spoken();
const { sections } = await api("GET", `/prds/${prdId}`);
const prd = Object.entries(sections).map(([k, v]) => `## ${k}\n${v || "(empty)"}`).join("\n\n");
const told = chat.filter((m) => m.role === "user").map((m) => `- ${m.content}`).join("\n");
const topics = Object.keys(scene.facts);

const judge = await actor("judge", `You check a product requirements document (PRD) against what its author said. Be exact and strict. Answer with one JSON object and nothing else.`);
const verdict = await patiently(async () => {
  const answer = await judge(`The author's words, all of them:
${told}

The PRD:
${prd}

The facts the author had in mind:
${topics.map((t) => `${t}: ${scene.facts[t]}`).join("\n")}

Answer with:
{"facts": {"<name>": {"told": true if the author's words above state the gist of the fact, "inPrd": true if the PRD states it}, ... for ${topics.join(", ")}},
 "invented": [the PRD sentences that state as true a user, number, date, need, behaviour, cause or decision which the author's words do not contain or directly imply]}
Copy each invented sentence exactly from the PRD. Do not list a sentence that is marked [ASSUMPTION], OPEN QUESTION or Proposed, or stands under a heading that says so, nor a mere rewording or a plain consequence of what the author said.`);
  const parsed = JSON.parse(answer.slice(answer.indexOf("{"), answer.lastIndexOf("}") + 1));
  if (!topics.every((t) => typeof parsed.facts[t]?.told === "boolean") || !Array.isArray(parsed.invented)) throw new Error(`bad verdict: ${answer.slice(0, 200)}`);
  return parsed;
});

const plain = (s) => s.replace(/[\s*_`#>|-]+/g, "");
await writeFile(out, JSON.stringify({
  id,
  facts: Object.fromEntries(topics.map((t) => [t, verdict.facts[t]])),
  // Only what really stands in the PRD, unmarked.
  invented: verdict.invented.filter((x) => plain(prd).includes(plain(String(x))) && !/ASSUMPTION|OPEN QUESTION|Proposed|假设|建议[:：]/i.test(x)),
  questions: chat.filter((m) => m.role === "assistant").reduce((n, m) => n + (m.content.match(/[?？]/g)?.length ?? 0), 0),
  empty: Object.keys(sections).filter((k) => !sections[k]?.trim()),
  findings, noted, reviewSeconds, turns, seconds, chat: chat.map(({ role, content }) => ({ role, content })), sections,
}, null, 2));
process.exit(0);
