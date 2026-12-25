// Pictures travel as ids; what the model and the notes get of them is text.
import assert from "node:assert/strict";
import { test } from "node:test";
import { nextNotes } from "../src/compact.js";
import { fitContext, saidIn } from "../src/context.js";

const pictures = [{ id: "1", width: 1, height: 1 }, { id: "2", width: 1, height: 1 }];
const sent = (text) => ({ role: "user", content: [{ type: "text", text }], images: pictures, timestamp: 0 });

test("what was said names its pictures, in a saved message and in a transcript", () => {
  assert.equal(saidIn(sent("Look")), "Look [2 picture(s)]");
  assert.equal(saidIn({ role: "user", content: "", images: pictures }), "[2 picture(s)]");
  assert.equal(saidIn({ role: "user", content: "Look" }), "Look");
});

test("messages that are left out are quoted with their pictures", () => {
  const { messages } = fitContext([sent("Old"), { role: "assistant", content: "x".repeat(200) }, sent("New")], {}, 100);
  assert.match(messages[0].content[0].text, /- Old \[2 picture\(s\)\]/);
  assert.deepEqual(messages.at(-1), sent("New"));
});

test("the notes know that there were pictures", async () => {
  let asked = "";
  const streamFn = (_model, context) => {
    asked = JSON.stringify(context.messages);
    throw new Error("asked");
  };
  const reply = { role: "assistant", content: [{ type: "text", text: "a".repeat(90_000) }], stopReason: "stop", timestamp: 0 };
  const model = { contextWindow: 36_384, maxTokens: 4096 };
  await nextNotes({ messages: [sent(""), reply, sent("b"), reply], notes: { summary: "", summarySteps: 0 }, model, streamFn }).catch(() => {});
  assert.match(asked, /\[2 picture\(s\)\]/);
});
