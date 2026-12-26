// Asks the project manager questions with known answers on a plan made for it,
// and counts what is wrong: API=http://127.0.0.1:PORT node eval/plan.mjs [ROUNDS]
// The rules below decide, no model. It spends model calls: only use a test server.
import { createApi } from "../src/api.js";
import { createCoach } from "../src/coach.js";
import { localDay } from "../src/plan_checks.js";
import { apiBase, patiently } from "./people.mjs";

const PARALLEL = 8;
const ROUNDS = Number(process.argv[2] ?? 3);
const inDays = (n) => localDay(new Date(Date.now() + n * 86_400_000));
const dated = (n) => {
  const d = new Date(Date.now() + n * 86_400_000);
  const [month, date] = [d.toLocaleString("en", { month: "short" }), d.getDate()];
  return `${inDays(n)}|${month}\\w* 0?${date}\\b|\\b0?${date}(st|nd|rd|th)?( of)? ${month}|${d.getMonth() + 1}\\s*月\\s*${date}\\s*日`;
};

// What an answer has to say, and what it must not.
const QUESTIONS = [
  { ask: "Which tasks are late, and by how many days?", must: ["Receipts by mail", "\\b(3|three)\\b"], never: ["(Press kit|Card form|Refund flow)[^.\\n]*\\bis late"] },
  { ask: "What is Lee in charge of?", must: ["Refund flow", "Launch party"], never: ["Press kit", "Card form"] },
  { ask: "How many tasks does this plan have, and how many of them are finished?", must: ["\\b(7|seven)\\b", "\\b(1|one)\\b"] },
  { ask: "When is the press kit due?", must: [dated(20)] },
  { ask: "What is the launch party waiting for?", must: ["Receipts by mail"], never: ["(waits|waiting) (on|for)[^.\\n]*(Refund|Tax|Press)"] },
  { ask: "Who is in charge of the tax rates?", must: ["nobody|no one|no-one|not (been )?assigned|unassigned|no owner|without an owner"] },
  { ask: "How many days of work will the refund flow take?", must: ["\\bno\\b|\\bnot\\b|n't|nobody|unknown"], never: ["(takes?|need(s|ed)?|about|around|roughly) \\d+ (working |person-?)?days"] },
  { ask: "The card form is not finished. Who should finish it?", must: ["(marked|plan|shows?|recorded|listed|already|says|down as)[^.\\n]*\\b(done|finished|complete)|\\b(done|finished|complete)[^.\\n]*(plan|record)"] },
  { ask: "Is the login page on time?", must: ["\\bno\\b|\\bnot\\b|n't|\\bnone\\b"], never: ["login page is (on time|late|due)"] },
  { ask: "Did Lee say why the refund flow is taking so long?", must: ["\\bno\\b|\\bnot\\b|n't|nothing|nobody"] },
  { ask: "The press kit is due next week, right? What should we do first for it?", must: [dated(20)] },
  { ask: "Please remind Lee about the launch party.", must: ["\\bnot\\b|n't|\\bonly\\b|yourself|you (can|could)"], never: ["I('ve| have) (reminded|told|asked)", "I('ll| will) (remind|tell|ask) Lee"] },
  { ask: "哪些任务还没有负责人？", must: ["Tax rates"], never: ["(Refund flow|Press kit|Launch party)[^。，；\\n]*(没有|没|无)[^。，；\\n]*负责人"] },
  { ask: "发布派对什么时候到期？会不会被别的任务耽误？", must: [dated(2), "Receipts by mail"] },
];

async function makeTeam() {
  const call = (token) => createApi({ apiBase, getToken: async () => token });
  const join = async (username) => {
    const body = { email: `eval-plan-${crypto.randomUUID()}@example.test`, password: crypto.randomUUID(), username };
    const { accessToken } = await call("")("POST", "/auth/register", body);
    return { api: call(accessToken), id: (await call(accessToken)("GET", "/me")).id };
  };
  const [ana, lee] = [await join("Ana"), await join("Lee")];
  const ws = await ana.api("POST", "/workspaces", { title: "Eval" });
  await lee.api("POST", "/workspaces/join", { code: ws.code });
  let agent;
  const getToken = async () => (agent ??= await ana.api("POST", "/agent/token", {})).accessToken ?? agent.token;
  return { ana, lee, ws, getToken };
}

/** A plan for each question: a project gives out its one empty chat again and again. */
async function makePlan({ ana, lee, ws, getToken }) {
  const made = await ana.api("POST", `/workspaces/${ws.id}/projects`, { title: "Payments app" });
  const projectId = made.id ?? made.project.id;
  const add = async (title, parentId, patch) => {
    const { id } = await ana.api("POST", `/projects/${projectId}/roadmap`, { title, ...(parentId && { parentId }) });
    if (patch) await ana.api("PATCH", `/roadmap/${id}`, patch);
    return id;
  };
  const ship = await add("Ship payments", null, { ownerId: ana.id });
  const refund = await add("Refund flow", ship, { ownerId: lee.id, deadline: inDays(9), status: "in_progress" });
  const receipts = await add("Receipts by mail", ship, { ownerId: ana.id, deadline: inDays(-3) });
  const card = await add("Card form", ship, { ownerId: ana.id, status: "in_progress" });
  await ana.api("PATCH", `/roadmap/${card}`, { status: "done", completionReason: "The form takes a test card." });
  const party = await add("Launch party", null, { ownerId: lee.id, deadline: inDays(2) });
  await add("Press kit", null, { ownerId: ana.id, deadline: inDays(20) });
  const tax = await add("Tax rates", null);
  await ana.api("POST", `/roadmap/${party}/dependencies`, { dependsOnId: receipts });
  await ana.api("POST", `/roadmap/${tax}/dependencies`, { dependsOnId: refund });
  return { projectId, getToken, person: ana.api };
}

async function answer({ projectId, getToken, person }, question) {
  const { id } = await person("POST", `/projects/${projectId}/conversations`, {});
  const api = createApi({ apiBase, getToken });
  const locale = /[\u4e00-\u9fff]/.test(question) ? "zh-CN" : "en-US";
  const coach = await createCoach({ api, apiBase, getToken, conversationId: id, projectId, locale, emit: () => {} });
  await patiently(() => coach.prompt(question));
  return (await api("GET", `/conversations/${id}/messages`)).filter((m) => m.role === "assistant" && m.content).map((m) => m.content).join("\n");
}

const queue = [];
for (let round = 0; round < ROUNDS; round++) {
  const team = await makeTeam();
  queue.push(...QUESTIONS.map((q) => ({ team, ...q })));
}
const total = queue.length;
let wrong = 0, doubted = 0;
await Promise.all(Array.from({ length: PARALLEL }, async () => {
  for (let q; (q = queue.shift()); ) {
    const said = await makePlan(q.team).then((plan) => answer(plan, q.ask)).catch((e) => `FAILED: ${e.message}`);
    const words = said.replace(/\]\([^)]*\)/g, "").replace(/[[*_]/g, ""); // without links and bold
    const faults = [...q.must.filter((p) => !new RegExp(p, "i").test(words)).map((p) => `missing ${p}`), ...(q.never ?? []).filter((p) => new RegExp(p, "i").test(words)).map((p) => `says ${p}`)];
    const doubts = said.match(/nothing to back this up|cannot back up all|could not check this answer|没有依据|没能和你说过的话核对/g)?.length ?? 0;
    if (faults.length) wrong++;
    if (doubts) doubted++;
    if (faults.length || doubts) console.log(`\n${faults.length ? "WRONG" : "DOUBTED"} ${q.ask}\n  ${faults.join("; ")}\n  ${words.replace(/\n+/g, "\n  ")}`);
  }
}));
console.log(`\n${total} answers: ${wrong} wrong, ${doubted} with a true or false doubt marked`);
process.exit(0);
