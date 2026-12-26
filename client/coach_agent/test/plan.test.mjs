// The project manager's rules, on a small plan held in memory. The server's own
// rules are tested in Go, and the live checks run the real server and model.
import assert from "node:assert/strict";
import { beforeEach, test } from "node:test";
import { ApiError } from "../src/api.js";
import { createPlanHarness } from "../src/plan_harness.js";

const id = (start) => `${start}-1111-4111-8111-111111111111`;
const task = (start, title, more) => ({ id: id(start), parentId: null, title, status: "pending", position: 0, dependsOn: [], access: "manage", updatedAt: "1", acceptance: "seen", ...more });
const NOW = new Date(2026, 11, 26, 12);
let nodes, handedIn, refusal, madeUp, harness, material, looks;
const late = { kind: "late", id: id("aaaa0001"), title: "Checkout", deadline: "2026-12-20T12:00:00Z", inCharge: "Lee" };
const blocked = { kind: "blocked", id: id("aaaa0002"), title: "Pay", waitsOn: [{ id: "x", restricted: true, ownerName: "Kim" }] };

const api = async (method, path, body) => {
  if (method === "POST") {
    if (refusal) throw Object.assign(new ApiError(409, { error: "refused", problems: refusal }));
    handedIn.push(body);
    return {};
  }
  return {
    "/projects/p": { title: "Shop", workspaceId: "w", prdId: "d", access: "edit" },
    "/projects/p/roadmap": nodes,
    "/projects/p/check": { findings: [late, blocked] },
    [`/projects/p/check?root=${late.id}`]: { findings: [late, blocked] },
    [`/projects/p/check?root=${blocked.id}`]: { findings: [blocked] },
    "/projects/p/changes": [{ state: "accepted", summary: "Before", changes: [{ action: "add", title: "Yes", ownerId: "u1", reason: "Shoppers asked", accepted: true }, { action: "add", title: "Gift wrap", accepted: false }] }],
    "/prds/d": { title: "Shop PRD", status: "approved", sections: { goals: "Sell" } },
    "/workspaces/w/members": [{ userId: "u1", username: "Lee", email: "lee@example.com", role: "member" }, { userId: "u2", username: "Leo", email: "leo@example.com", role: "admin" }],
    "/conversations/c/messages": [{ role: "user", content: "we need refunds" }],
  }[path];
};
const said = { kind: "said", quote: "we need refunds" };
const add = (more) => ({ action: "add", title: "Refunds", acceptance: "One comes back", reason: "Asked for", source: said, ...more });
const propose = (...changes) => harness.propose(JSON.stringify({ summary: "Refunds", changes }), NOW);
const readAll = () => harness.saw([...harness.view.byId.values()]);

beforeEach(async () => {
  [handedIn, refusal, madeUp, looks] = [[], null, [], []];
  nodes = [
    task("aaaa0001", "Checkout", { daysLeft: -6, deadline: "2026-12-20T12:00:00Z", ownerName: "Lee", status: "in_progress" }),
    task("aaaa0002", "Pay", { parentId: id("aaaa0001"), acceptance: "", dependsOn: [id("bbbb0001")], deadline: "2027-01-10T12:00:00Z" }),
    task("bbbb0001", "Ship", { position: 1, status: "done" }),
  ];
  harness = createPlanHarness({ api, projectId: "p", rootId: id("aaaa0001"), conversationId: "c", prove: async ({ lines, material: m, effort }) => (looks.push(effort), material = m, lines).map((l) => (madeUp.includes(l.line) || (!effort && l.line === "Doubtful.") ? { ...l, why: "that Lee agreed" } : l)) });
  await harness.load();
});

test("the plan reads as a tree, with names long enough to tell tasks apart", () => {
  assert.equal(harness.view.outline(), [
    "- #aaaa0001 Checkout; in progress; in charge: Lee; due 2026-12-20, 6 days late",
    '  - #aaaa0002 Pay; not started; due 2027-01-10; waits on #bbbb0001; no "done when"',
    "- #bbbb0001 Ship; done"].join("\n"));
  assert.equal(harness.view.find("#aaaa"), undefined, "a name two tasks share");
  assert.equal(harness.view.find("bbbb").title, "Ship");
});

test("the model is told what the server found and what the person decided", () => {
  const status = harness.status(NOW);
  for (const part of ["Saturday, 2026-12-26", "#aaaa0001 Checkout and what is below it", "1 late:", "ask Kim", "accepted, except: add Gift wrap", '"Shop PRD", approved']) assert.ok(status.includes(part), part);
});

test("an opened task scopes findings but keeps dependencies elsewhere in the plan", async () => {
  const pay = createPlanHarness({ api, projectId: "p", rootId: blocked.id, conversationId: "c" });
  await pay.load();
  await pay.refresh();
  assert.match(pay.status(NOW), /check finds in #aaaa0002 Pay and its sub-tasks/);
  assert.match(pay.findings(), /ask Kim/);
  assert.doesNotMatch(pay.findings(), /Checkout/);
  assert.equal(pay.view.find("bbbb").title, "Ship");
});

test("someone who may only view is told what they can change all the same", async () => {
  const viewer = async (method, path) => path === "/projects/p" ? { ...(await api(method, path)), access: "view" } : api(method, path);
  nodes[1].canWrite = true;
  const theirs = createPlanHarness({ api: viewer, projectId: "p", conversationId: "c" });
  await theirs.load();
  assert.match(theirs.status(NOW), /can view it\. They can change only: #aaaa0002 Pay\. Suggest no change to the rest\./);
});

test("on My Work the model is told which tasks are the person's own", async () => {
  const mine = createPlanHarness({ api, projectId: "p", mine: [id("aaaa0001"), id("bbbb0001"), id("eeee0001")], conversationId: "c" });
  await mine.load();
  assert.match(mine.status(NOW), /check finds in the whole plan:\n1 late:/);
  assert.match(mine.status(NOW), /their own work\. "My tasks" means exactly these and their sub-tasks: #aaaa0001 Checkout \(sub-tasks: 1\), #bbbb0001 Ship \(sub-tasks: 0\)\./);
});

test("a list goes out with whole ids and people, tied to the chat", async () => {
  readAll();
  assert.equal(await propose(add({ ref: "r", parentId: "#aaaa0001", ownerId: "lee" }), { action: "wait", taskId: "#aaaa0002", onId: "r", reason: "Order", source: { kind: "task", taskId: "#bbbb" } }), 2);
  const [{ conversationId, changes }] = handedIn;
  assert.equal(conversationId, "c");
  assert.deepEqual([changes[0].parentId, changes[0].ownerId, changes[1].taskId, changes[1].onId, changes[1].source.taskId], [id("aaaa0001"), "u1", id("aaaa0002"), "r", id("bbbb0001")]);
});

test("a list with a fault is not handed in, and every fault is named", async () => {
  readAll();
  await assert.rejects(propose(add({ parentId: "#cccc" }), add({ ownerId: "le" }), { action: "edit", taskId: "#bbbb", title: "x" }), (e) => e.message.includes('change 1: parentId "#cccc" is no task') && e.message.includes('change 2: "le" is more than one person') && !e.message.includes("change 3"));
  await assert.rejects(propose(add({ title: "pay" }), add({ deadline: "2026-12-25" })), /unfinished task "pay" already[\s\S]*2026-12-25 has passed/);
  await assert.rejects(harness.propose("{nope"), /no JSON/);
  assert.deepEqual(handedIn, []);
});

test("a task that changed since it was read is not touched blindly", async () => {
  const edit = { action: "edit", taskId: "#aaaa0002", title: "Pay by card", reason: "Clearer", source: said };
  await assert.rejects(propose(edit), /you never did: read it/);
  readAll();
  nodes = nodes.map((n) => ({ ...n, updatedAt: "2" }));
  await assert.rejects(propose(edit), /has changed since you read it/);
  readAll();
  await propose(edit);
  assert.equal(handedIn.length, 1);
});

test("a missing 'done when', a late date and a made-up reason are sent back once", async () => {
  readAll();
  madeUp = ["Lee agreed to it"];
  const change = add({ parentId: "#aaaa0002", acceptance: "", deadline: "2027-01-20", reason: "Lee agreed to it" });
  await assert.rejects(propose(change), /"acceptance"[\s\S]*due after the task it belongs under \(2027-01-10\)/);
  await assert.rejects(propose(change), /nobody said that Lee agreed/);
  await propose(change);
  assert.equal(handedIn.length, 1);
});

test("what the server refuses comes back per change, in words that help", async () => {
  readAll();
  refusal = [{ change: 0, code: "change_source", error: "x" }, { change: 1, code: "other", error: "the server's words" }];
  await assert.rejects(propose(add(), add({ title: "Two" })), /change 1: its source could not be found[\s\S]*change 2: the server's words/);
});

test("task names become links, and made-up ones only words", async () => {
  const answer = await harness.reply("Start with [Pay](#aaaa0002), then #bbbb0001 and [Ghost](#dddd). See issue #12 and [Law](https://a.example/#aaaa0002).", []);
  assert.ok(answer.startsWith(`Start with [Pay](/projects/p/roadmap/${id("aaaa0002")}), then [Ship](/projects/p/roadmap/${id("bbbb0001")}) and Ghost.`), answer);
  assert.ok(answer.includes("issue #12") && answer.includes("(https://a.example/#aaaa0002)"), answer);
});

test("an answer is checked against the tasks as read and the changes suggested", async () => {
  await harness.reply("Yes is for Lee.", []);
  assert.ok(material.includes("title: Yes; ownerId: Lee; reason: Shoppers asked"));
  assert.ok(!material.includes("done when: seen"), "a task it has not read");
  readAll();
  await harness.reply("Yes is for Lee.", []);
  assert.ok(material.includes("done when: seen"));
});

test("a sentence is marked only when a second, careful look doubts it too", async () => {
  madeUp = ["Lee agreed."];
  assert.equal(await harness.reply("Fine. Doubtful. Lee agreed.", []), "Fine. Doubtful. Lee agreed. *(I have nothing to back this up)*");
  assert.deepEqual(looks, [undefined, "low"]);
});
