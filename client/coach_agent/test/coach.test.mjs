// The real agent and shell against a small HTTP server that plays our API and a
// scripted model. The live checks run the real server and model.
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { after, beforeEach, test } from "node:test";
import { createApi } from "../src/api.js";
import { SECTIONS } from "../src/commands.js";
import { createCoach } from "../src/coach.js";
import { TOPICS } from "../src/guide.js";

const OTHER = "11111111-1111-4111-8111-111111111111";
const PAST = "22222222-2222-4222-8222-222222222222";
const GUIDE = { run: "insideout field none" }; // shows the guide that a draft waits for
const OLD_GOAL = "Teachers edit their lesson notes offline.";
let reviews, script, saved, files, prd, calls, events, saves, onCheck, notes, summaries, asked, sent, coaching;
const realFetch = globalThis.fetch; // each coach wraps it

const server = createServer(async (req, res) => {
  res.setHeader("Connection", "close"); // one test cuts all connections: the next must not reuse a dead one
  let raw = "";
  for await (const chunk of req) raw += chunk;
  const body = raw ? JSON.parse(raw) : undefined;
  const path = req.url.replace("/api/v1", "");
  calls.push(`${req.method} ${path}`);
  const json = (status, value) => res.writeHead(status, { "Content-Type": "application/json" }).end(JSON.stringify(value));
  if (path === "/conversations/c/state" && req.method === "GET") return json(200, { messages: saved, files, ...notes });
  if (path === "/conversations/c/state") {
    const isCheck = !body.messages.length && !Object.keys(body.files).length;
    if (isCheck) await onCheck?.();
    const outcome = isCheck ? 0 : saves.shift(); // a status, or "lost": stored without an answer
    if (outcome > 0) return json(outcome, { error: "not saved" });
    if (body.after !== saved.length) return json(409, { error: "moved on" });
    saved.push(...body.messages);
    for (const [name, text] of Object.entries(body.files)) text === null ? delete files[name] : (files[name] = text);
    if (outcome === "lost") return res.destroy();
    return res.writeHead(204).end();
  }
  if (path === "/conversations/c/draft") {
    if (prd.sections[body.section] !== body.was) return json(409, { error: "the PRD changed since you read it" });
    prd.sections[body.section] = body.markdown;
    return json(200, prd);
  }
  if (path === "/conversations/c/summary") {
    if (body.from !== notes.summarySteps) return json(409, { error: "summarised already" });
    notes = { summary: body.summary, summarySteps: body.summarySteps };
    return res.writeHead(204).end();
  }
  if (path === "/prds/p/coaching") return json(200, coaching);
  if (path === "/conversations/c/messages") return json(200, []);
  if (path === "/conversations/c/facts") {
    coaching.facts.push({ id: `${coaching.facts.length}abc-1`, ...body });
    return json(200, coaching);
  }
  if (path === "/conversations/c/review") {
    coaching = { ...coaching, reviewed: true, findings: body.findings };
    return json(200, coaching);
  }
  if (path === "/prds/p") return json(200, prd);
  if (path === "/prds/p/conversations") return json(200, [{ id: "c", title: "This one", lastMessageAt: "2026-12-25T00:00:00Z" }, { id: PAST, title: "Maple Hill", lastMessageAt: "2026-12-20T10:00:00Z" }]);
  if (path === `/conversations/${PAST}/messages`) return json(200, [{ role: "user", content: "Bells ring late." }]);
  if (path === `/conversations/c/prds/${OTHER}/read`) return json(200, { ...prd, id: OTHER, title: "Old plan", sections: { goals: OLD_GOAL } });
  if (path.endsWith("/api/stream")) {
    const forNotes = path === "/conversations/c/summary/api/stream";
    const step = (forNotes ? summaries : path.includes("/review/") ? reviews : script).shift();
    if (forNotes) asked.push(JSON.stringify(body.context.messages));
    else sent = body.context.messages;
    if (!step) return json(502, { error: "nothing scripted" });
    if (step.status) return json(step.status, step.body);
    res.writeHead(200, { "Content-Type": "text/event-stream" });
    const send = (e) => res.write(`event: ${e.type}\ndata: ${JSON.stringify(e)}\n\n`);
    send({ type: "start" });
    if (step.text) {
      send({ type: "text_start", contentIndex: 0 });
      send({ type: "text_delta", contentIndex: 0, delta: step.text });
    }
    for (let i = 0; i < step.slowly; i++) {
      await sleep(60);
      if (i % 2) res.write(": ping\n\n");
      else send({ type: "text_delta", contentIndex: 0, delta: "." });
    }
    if (step.hang) return;
    if (step.error) {
      send({ type: "error", reason: "error", errorMessage: step.error, usage });
    } else if (step.report) {
      send({ type: "toolcall_start", contentIndex: 0, id: `t${calls.length}`, toolName: "report" });
      send({ type: "toolcall_end", contentIndex: 0, toolCall: { type: "toolCall", id: `t${calls.length}`, name: "report", arguments: { answers: step.report } } });
      send({ type: "done", reason: "toolUse", usage });
    } else if (step.run) {
      send({ type: "toolcall_start", contentIndex: 0, id: `t${calls.length}`, toolName: "bash" });
      send({ type: "toolcall_end", contentIndex: 0, toolCall: { type: "toolCall", id: `t${calls.length}`, name: "bash", arguments: { command: step.run } } });
      send({ type: "done", reason: "toolUse", usage });
    } else {
      send({ type: "text_end", contentIndex: 0 });
      send({ type: "done", reason: "stop", usage });
    }
    return res.end();
  }
  json(404, { error: "not found" });
});
const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));
const usage = { input: 0, output: 0, cacheRead: 0, cacheWrite: 0, totalTokens: 0, cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0, total: 0 } };
await new Promise((ok) => server.listen(0, "127.0.0.1", ok));
after(() => server.closeAllConnections() ?? server.close());

beforeEach(() => {
  [script, saved, files, calls, events, saves, onCheck] = [[], [], {}, [], [], [], null];
  globalThis.fetch = realFetch;
  [notes, summaries, asked, sent] = [{ summary: "", summarySteps: 0 }, [], [], null];
  reviews = [];
  coaching = { reviewed: false, findings: [], facts: [{ id: "aaaa-1", kind: "field", topic: "field", text: "none", quote: "" }, ...TOPICS.map(([topic], i) => ({ id: `${i}ccc-1`, kind: "said", topic, text: topic, quote: topic }))] };
  prd = { id: "p", title: "Open", status: "draft", updatedAt: "2026-12-25T00:00:00Z", sections: { goals: "" } };
});

function start(streamToken, options) {
  const apiBase = `http://127.0.0.1:${server.address().port}/api/v1`;
  const getToken = async () => "t";
  return createCoach({ api: createApi({ apiBase, getToken }), apiBase, getToken: streamToken ?? getToken, conversationId: "c", prdId: "p", locale: "zh-CN", retryDelay: 1, saveDelays: [1, 1, 1], emit: (e) => events.push(e), ...options });
}
const output = () => events.filter((e) => e.type !== "delta" && e.type !== "activity");

test("drafts in Chinese, keeps a note and restores both", async () => {
  script = [
    GUIDE,
    { run: "insideout prd > /tmp/prd.md; echo 用户是老师 > notes.md; echo hi > /tmp/x" },
    { run: "insideout draft goals <<'EOF'\n每天让老师按时收到通知\nEOF" },
    { text: "写好了目标。" },
  ];
  await (await start()).prompt("写目标");
  assert.equal(prd.sections.goals, "每天让老师按时收到通知");
  assert.deepEqual(files, { "notes.md": "用户是老师\n" });
  assert.deepEqual(output(), [{ type: "drafted", section: "goals" }, { type: "message", text: "写好了目标。" }]);
  assert.deepEqual(saved.map((m) => m.role), ["user", "assistant", "toolResult", "assistant", "toolResult", "assistant", "toolResult", "assistant"]);

  script = [{ run: "cat notes.md" }, { text: "好" }];
  await (await start()).prompt("笔记里有什么？");
  assert.match(JSON.stringify(saved.at(-2)), /用户是老师/);
});

test("a read is asked for only after the reply it belongs to is saved, and is shown; pictures travel as ids", async () => {
  script = [{ run: `insideout read ${OTHER}` }, { text: "Found it." }];
  const images = [{ id: PAST, width: 4, height: 3 }];
  await (await start()).prompt("Did we try this?", images);
  assert.deepEqual([sent.findLast((m) => m.role === "user").images, saved[0].images], [images, images]);
  const read = calls.indexOf(`POST /conversations/c/prds/${OTHER}/read`);
  assert.equal(calls[read - 1], "POST /conversations/c/state");
  assert.deepEqual(output()[0], { type: "source", id: OTHER, title: "Old plan" });
});

test("never overwrites text it has not read", async () => {
  prd.sections.goals = "Mine";
  script = [GUIDE, { run: "echo x twice | insideout draft goals" }, { run: "insideout prd goals" }, { text: "ok" }];
  const coach = await start();
  await coach.prompt("go");
  assert.equal(prd.sections.goals, "Mine");
  prd.sections.goals = "Mine, edited";
  script = [{ run: "echo x twice | insideout draft goals" }, { run: "echo x twice | insideout draft goals" }, { text: "ok" }];
  await coach.prompt("go");
  assert.equal(prd.sections.goals, "Mine, edited");
});

test("text counts as read only once the model has been shown it", async () => {
  const draft = "insideout draft goals <<'EOF'\nx twice\nEOF";
  const coach = await start();
  script = [GUIDE, { text: "ok" }];
  await coach.prompt("go");
  for (const run of [`insideout prd goals && ${draft}`, `insideout prd > /dev/null; ${draft}`, "insideout prd | head -2"]) {
    prd.sections.goals = `Newer than ${run.length}`;
    script = [{ run }, { text: "ok" }];
    await coach.prompt("go");
    assert.equal(prd.sections.goals, `Newer than ${run.length}`, run);
  }
  prd.sections = { background: "b".repeat(30_000), goals: "Past the cut" };
  script = [{ run: "insideout prd" }, { run: draft }, { run: "insideout prd goals" }, { text: "ok" }];
  await coach.prompt("go");
  assert.equal(prd.sections.goals, "Past the cut");
  script = [{ run: draft }, { text: "ok" }]; // now it has read it
  await coach.prompt("go");
  assert.equal(prd.sections.goals, "x twice");
});

test("another PRD's text is not kept, and a broken link does no harm", async () => {
  script = [{ run: `insideout read ${OTHER} > other.md; echo mine > notes.md; ln -s nope link` }, { text: "ok" }];
  await (await start()).prompt("go");
  assert.deepEqual(files, { "notes.md": "mine\n" });
  assert.match(JSON.stringify(saved), /not kept after this visit[^"]*other\.md/);
});

test("what was never delivered goes back to the person", async () => {
  await assert.rejects((await start()).prompt("x".repeat(10_001)), { code: "message_too_long", undone: true });
  const signedOut = await start(async () => Promise.reject(Object.assign(new Error("no session"), { status: 401 })));
  await assert.rejects(signedOut.prompt("hi"), { status: 401, undone: true });

  script = [{ text: "Half a", hang: true }];
  const coach = await start();
  saves = [409];
  const turn = coach.prompt("go");
  const failed = assert.rejects(turn, { status: 409, reload: true, undone: true });
  while (!events.some((e) => e.type === "delta")) await new Promise((ok) => setTimeout(ok, 5));
  coach.stop();
  await failed;
});

test("a refused message is taken back with the server's reason, and the next one works", async () => {
  script = [{ status: 429, body: { error: "slow down", code: "app_throttle", retryAfterSeconds: 9 } }];
  const coach = await start();
  await assert.rejects(coach.prompt("one"), { status: 429, code: "app_throttle", retryAfterSeconds: 9, undone: true });
  script = [{ error: "circuit_open: later" }];
  await assert.rejects(coach.prompt("two"), { code: "circuit_open", message: "later", undone: true });
  assert.equal(saved.length, 0);
  script = [{ text: "hi" }];
  await coach.prompt("three");
  assert.deepEqual(saved.map((m) => m.role), ["user", "assistant"]);
  assert.match(JSON.stringify(saved[0]), /three/);
});

test("stop keeps what was said", async () => {
  script = [{ text: "Half a", hang: true }];
  const coach = await start();
  const turn = coach.prompt("go");
  while (!events.length) await new Promise((ok) => setTimeout(ok, 5));
  coach.stop();
  await turn;
  assert.match(JSON.stringify(saved.at(-1)), /Half a.*aborted/);
});

const modelCalls = () => calls.filter((c) => c.endsWith("/api/stream")).length;

test("a stale tab asks for a reload before the model is called", async () => {
  const coach = await start();
  saved.push(say("user", "from another tab"));
  await assert.rejects(coach.prompt("go"), { status: 409, reload: true, undone: true });
  onCheck = () => server.closeAllConnections();
  await assert.rejects(coach.prompt("go"), { status: 0, reload: false, undone: true });
  assert.equal(modelCalls(), 0);
});

test("Stop during the check gives the text back", async () => {
  const coach = await start();
  const checking = new Promise((ok) => (onCheck = () => (ok(), new Promise(() => {}))));
  const failed = assert.rejects(coach.prompt("go"), { code: "stopped", undone: true });
  await checking;
  coach.stop();
  await failed;
  assert.equal(modelCalls(), 0);
  onCheck = null;
  script = [{ text: "ok" }];
  await coach.prompt("go");
  assert.equal(saved.length, 2);
});

test("a save is tried again, and one whose answer was lost is not stored twice", async () => {
  const coach = await start();
  for (const outcomes of [[503, 503], ["lost"], ["lost", 503]]) {
    [saves, script] = [[...outcomes], [{ text: `after ${outcomes}` }]];
    const before = saved.length;
    await coach.prompt("go");
    assert.deepEqual(saved.slice(before).map((m) => m.role), ["user", "assistant"], `${outcomes}`);
  }
  script = [{ text: "never saved" }];
  saves = [503, 503, 503, 503];
  await assert.rejects(coach.prompt("go"), { status: 503, undone: true });
  assert.equal(saved.length, 6);
});

test("a save that another tab overtook asks for a reload, also after a retry", async () => {
  for (const outcomes of [[409], [503, 409]]) {
    const coach = await start();
    [script, saves] = [[{ text: "late" }], outcomes];
    await assert.rejects(coach.prompt("go"), { status: 409, reload: true, undone: true });
  }
  assert.equal(saved.length, 0);
});

test("a silent reply ends as a lost connection; pings and slow text keep it going", async () => {
  script = [{ text: "Half a", hang: true }, { hang: true }, { text: "Slow", slowly: 6 }];
  const coach = await start(undefined, { silence: 200 });
  await assert.rejects(coach.prompt("go"), (e) => e.status === 0 && !e.undone);
  assert.match(JSON.stringify(saved.at(-1)), /Half a/);
  await assert.rejects(coach.prompt("go"), { status: 0, undone: true });
  await coach.prompt("go");
  assert.match(JSON.stringify(saved.at(-1)), /Slow\.\.\./);
});

test("the page hears what each command does and when it ends", async () => {
  script = [GUIDE, { run: "echo x twice | insideout draft goals" }, { run: "echo x twice | insideout draft users" }, { run: "insideout draft nonsense; insideout find x" }, { text: "ok" }];
  await (await start()).prompt("go"); // here users is not what the shell read, and find has no route: both fail
  const seen = events.filter((e) => e.type === "activity" || e.type === "drafted").map((e) => `${e.what ?? e.type} ${e.section ?? ""}`.trim());
  assert.deepEqual(seen, ["think", "activity", "write goals", "drafted goals", "activity", "write users", "activity", "write", "activity", "find", "activity"]);
  assert.deepEqual(events.findLast((e) => e.type === "activity"), { type: "activity", what: null });
});

test("a draft waits for its topics and passes the checks; the coach sees what is missing", async () => {
  coaching.facts = [];
  prd.sections = { background: "", goals: "" };
  const draft = (text) => ({ run: `insideout draft goals <<'EOF'\n${text}\nEOF` });
  const refused = () => JSON.stringify(sent.filter((m) => m.role === "toolResult").at(-1));
  const coach = await start();
  const tryOut = async (...steps) => {
    script = [...steps, { text: "ok" }];
    await coach.prompt("Fewer gaps: under five a month");
    return refused();
  };
  assert.match(await tryOut(draft("Under 5 gaps a month")), /which fields/);
  assert.match(await tryOut({ run: "insideout field health" }, draft("Under 5 gaps a month")), /too early to write goals.*goal: /);
  assert.match(JSON.stringify(sent), /Field: health.*Not settled yet.*intendedUse/);
  assert.match(await tryOut({ run: "insideout note <<'EOF'\ngoal: Under five gaps a month\n> under five a month\nEOF" }, draft("Under 5 gaps a month, 30% cheaper")), /never gave these numbers: 30/);
  assert.match(await tryOut({ run: "insideout note <<'EOF'\nrisk: ?\n> under five a month\nEOF" }), /did not say that they do not know/);
  assert.match(await tryOut(draft("Under 5 gaps a month, and easy")), /wrote goals/);
  assert.equal(prd.sections.goals, "Under 5 gaps a month, and easy");
});

test("the first full version is reviewed once, by an agent that has to answer everything", async () => {
  prd.sections = Object.fromEntries(SECTIONS.map((s) => [s, `Text of ${s}.`]));
  const coach = await start();
  const answers = Array.from({ length: 10 }, (_, i) => ({ question: i + 1, pass: i !== 2, quote: "Text of goals" }));
  const bad = { question: 3, pass: false, section: "goals", severity: "major", quote: "Not there", issue: "No measure", suggestion: "Name one" };
  reviews = [{ error: "model: said nothing" }, { report: answers }, { report: answers.with(2, { ...bad, quote: "Text of goals" }) }];
  await coach.reviewFirst();
  assert.deepEqual(coaching.findings.map((f) => [f.section, f.quote]), [["goals", "Text of goals"]]);
  assert.deepEqual(events.at(-1), { type: "review" });
  await coach.reviewFirst();
  assert.equal(calls.filter((c) => c.endsWith("/review/api/stream")).length, 3);
  script = [{ text: "ok" }];
  await coach.prompt("go");
  assert.match(JSON.stringify(sent), /reviewer's open points.*No measure/);
});

test("earlier chats can be listed and read", async () => {
  script = [{ run: "insideout chats" }, { run: `insideout chat ${PAST}` }, { text: "ok" }];
  const coach = await start();
  await coach.prompt("go");
  const shown = JSON.stringify(sent.filter((m) => m.role === "toolResult"));
  assert.match(shown, new RegExp(`${PAST}  Maple Hill  \\(2026-12-20\\).*User: Bells ring late\\.`));
  assert.ok(!shown.includes("This one"));
  const before = calls.length;
  script = [{ run: "insideout chat ../prds" }, { text: "ok" }];
  await coach.prompt("go");
  assert.match(JSON.stringify(sent.at(-1)), /usage: insideout chat/);
  assert.ok(!calls.slice(before).some((c) => c.includes("messages") || (c.includes("prds") && !c.endsWith("/coaching"))));
});

const say = (role, text) => ({ role, content: [{ type: "text", text }], timestamp: 0, ...(role === "assistant" && { stopReason: "stop", usage }) });

test("a long chat is summarised by Pi and goes on from the notes, also after a reload", async () => {
  const coach = await start();
  const turn = async (text, answer) => {
    script = [{ text: answer }];
    await coach.prompt(text);
    await coach.compact();
  };
  await turn("The school is Maple Hill.", "a".repeat(50_000));
  assert.equal(asked.length, 0, "not long yet");
  summaries = [{ status: 502, body: { error: "no" } }, { error: "transient: no" }, { text: "The school: MH." }];
  await turn("Go on.", "b".repeat(50_000));
  assert.equal(asked.length, 3, "a failed summary is tried again");
  assert.match(asked[2], /\[User\]: The school is Maple Hill\..*aaaa.*exactly as they gave it/);
  assert.equal(notes.summary, "The school: MH.");
  assert.equal(notes.summarySteps, 3, "Pi keeps the newest reply, which alone is over the budget");

  await turn("Which school?", "Maple Hill.");
  const text = JSON.stringify(sent.filter((m) => m.role !== "system"));
  assert.match(text, /The school: MH\..*word for word.*- The school is Maple Hill\..*- Go on\..*bbbb.*Which school\?/);
  assert.ok(!text.includes("aaaa"));
  assert.equal(saved.length, 6, "every message is still saved");

  script = [{ text: "Maple Hill." }];
  const again = await start();
  await again.prompt("Again: which school?");
  assert.match(JSON.stringify(sent), /The school: MH\..*Again: which school\?/);

  summaries = [{ text: "The school: MH. More." }];
  const asks = asked.length;
  script = [{ text: "c".repeat(90_000) }];
  await again.prompt("More.");
  await again.compact();
  assert.match(asked[asks], /<previous-summary>\\nThe school: MH\./);
  assert.ok(notes.summarySteps > 3);
});

test("other PRDs' text never reaches the notes", async () => {
  script = [{ run: `insideout read ${OTHER}` }, { text: "a".repeat(90_000) }];
  summaries = [{ text: "Notes." }];
  const coach = await start();
  await coach.prompt("Look");
  await coach.compact();
  assert.ok(asked.length && !asked.join().includes(OLD_GOAL));
});

test("a reply waits for notes rather than leave messages out, and Stop ends the wait", async () => {
  const long = () => Array.from({ length: 6 }, (_, i) => [say("user", `Fact ${i}.`), say("assistant", `${i}`.repeat(30_000))]).flat();
  saved = long();
  summaries = Array.from({ length: 6 }, () => ({ text: "Notes made in time." }));
  script = [{ text: "ok" }];
  await (await start()).prompt("Go on");
  assert.match(JSON.stringify(sent), /Notes made in time/);

  [saved, notes, summaries] = [long(), { summary: "", summarySteps: 0 }, []]; // they fail
  script = [{ text: "ok" }];
  await (await start()).prompt("Go on");
  assert.match(JSON.stringify(sent), /- Fact 0\..*Go on/, "the person's words are there without notes");

  [saved, notes, summaries] = [long(), { summary: "", summarySteps: 0 }, [{ text: "Half", hang: true }]];
  const coach = await start();
  const before = asked.length;
  const turn = coach.prompt("Go on");
  while (asked.length === before) await new Promise((ok) => setTimeout(ok, 5));
  coach.stop();
  await turn;
});
