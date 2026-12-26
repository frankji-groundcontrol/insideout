import assert from "node:assert/strict";
import { test } from "node:test";
import { honest, statements } from "../src/reply.js";

const doubt = (...bad) => async (all) => all.map((line) => ({ line, ...(bad.some((b) => line.includes(b)) && { why: "made up" }) }));

test("a question is checked, too, since it may take something for granted", async () => {
  const text = "Good.\n\n- Since most nurses are new, who trains them?\n- Who decides?";
  assert.deepEqual(statements(text), ["Good.", "Since most nurses are new, who trains them?", "Who decides?"]);
  const out = await honest(text, async (all) => all.map((line) => ({ line, ...(/new/.test(line) && { why: "new" }) })), new Set());
  assert.equal(out, "Good.\n\n- Since most nurses are new, who trains them? *(I have nothing to back this up)*\n- Who decides?");
});

test("a paragraph gets one mark at its end, and a quotation stays whole", async () => {
  const text = 'It shows two ideas: "People lose signal. Keep receipts." Both are new. Yes.\n\nYes.\n| a | Made up |';
  assert.deepEqual(statements(text), ['It shows two ideas: "People lose signal. Keep receipts."', "Both are new.", "Yes.", "Yes.", "| a | Made up |"]);
  assert.equal(await honest(text, doubt("lose", "new", "Made"), new Set()),
    'It shows two ideas: "People lose signal. Keep receipts." Both are new. Yes. *(I cannot back up all of this)*\n\nYes.\n| a | Made up *(I have nothing to back this up)* |');
  assert.equal(await honest("他说“很慢。很贵。”是的。", doubt("很慢"), new Set()), "他说“很慢。很贵。”是的。（其中有的地方我没有依据）");
});
