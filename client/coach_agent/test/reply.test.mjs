import assert from "node:assert/strict";
import { test } from "node:test";
import { honest, leftOff, PICTURE, statements, twice } from "../src/reply.js";

const doubt = (...bad) => async (all) => all.map((line) => ({ line, ...(bad.some((b) => line.includes(b)) && { why: "made up" }) }));

test("the coach's own questions carry no mark, but a made-up link in one does", async () => {
  const text = "Good.\n\n- Since most nurses are new, who trains them?\n- Who decides?";
  assert.deepEqual(statements(text), ["Good.", "Since most nurses are new, who trains them?", "Who decides?"]);
  assert.equal(await honest(text, doubt("new"), new Set()), text);
  assert.equal(await honest("**谁先用：**店员，还是顾客？", doubt("店员"), new Set()), "**谁先用：**店员，还是顾客？");
  assert.match(await honest("Like https://made.up/page?", doubt(), new Set()), /nothing to back this up/);
});

test("a paragraph gets one mark at its end, and a quotation stays whole", async () => {
  const text = 'It shows two ideas: "People lose signal. Keep receipts." Both are new. Yes.\n\nYes.\n| a | Made up |';
  assert.deepEqual(statements(text), ['It shows two ideas: "People lose signal. Keep receipts."', "Both are new.", "Yes.", "Yes.", "| a | Made up |"]);
  assert.equal(await honest(text, doubt("lose", "new", "Made"), new Set()),
    'It shows two ideas: "People lose signal. Keep receipts." Both are new. Yes. *(I cannot back up all of this)*\n\nYes.\n| a | Made up *(I have nothing to back this up)* |');
  assert.equal(await honest("他说“很慢。很贵。”是的。", doubt("很慢"), new Set()), "他说“很慢。很贵。”是的。（其中有的地方我没有依据）");
});

test("a message that ran out of steps says what is written and what is missing", () => {
  assert.equal(leftOff(["Non-Goals"], ["Target Users & Personas"], false), "I ran out of steps for this message, so I stopped here.\n\nWritten: **Non-Goals**.\n\nStill empty: **Target Users & Personas**. Say \"go on\" and I will write the rest.");
  assert.match(leftOff(["非目标", "功能需求"], [], true), /已写好：\*\*非目标\*\*、\*\*功能需求\*\*。$/);
});

test("the careful look knows what the coach read from a picture", async () => {
  const looks = [];
  const prove = async ({ material, lines }) => (looks.push(material), lines.map((l) => ({ ...l, ...(!material.includes("PRDs: 0") && /no PRD/.test(l.line) && { why: "not said" }) })));
  const lines = [{ line: "PRDs: 0" }, { line: "The app shows no PRD." }];
  assert.ok((await twice(prove)({ lines, material: `${PICTURE}\nTalk` })).every((l) => !l.why));
  assert.ok((await twice(prove)({ lines, material: "Talk" })).some((l) => l.why), "without a picture nothing is added");
});
