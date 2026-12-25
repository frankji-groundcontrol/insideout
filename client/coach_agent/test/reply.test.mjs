import assert from "node:assert/strict";
import { test } from "node:test";
import { honest, statements } from "../src/reply.js";

test("a question is checked, too, since it may take something for granted", async () => {
  const text = "Good.\n\n- Since most nurses are new, who trains them?\n- Who decides?";
  assert.deepEqual(statements(text), ["Good.", "Since most nurses are new, who trains them?", "Who decides?"]);
  const out = await honest(text, async (all) => all.map((line) => ({ line, ...(/new/.test(line) && { why: "new" }) })), new Set());
  assert.equal(out, "Good.\n\n- Since most nurses are new, who trains them? *(I have nothing to back this up)*\n- Who decides?");
});
