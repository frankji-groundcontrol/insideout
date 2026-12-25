import assert from "node:assert/strict";
import { test } from "node:test";
import { fitContext } from "../src/context.js";

test("fitContext keeps the newest messages, the notes and the person's words", () => {
  const long = (role, text) => ({ role, content: text.repeat(100) });
  const all = [{ role: "system", content: "s" }, long("user", "a"), long("assistant", "b"), long("user", "c"), long("toolResult", "d"), long("assistant", "e")];
  assert.deepEqual(fitContext(all), { messages: all, gap: 0 });
  const older = fitContext(all, {}, 350);
  assert.deepEqual([older.messages[0], ...older.messages.slice(2)], [all[0], ...all.slice(3)]);
  assert.equal(older.gap, 2);
  assert.match(older.messages[1].content[0].text, /older messages are not shown[^]*- a{100}/);
  const midTurn = fitContext(all, { summary: "S", summarySteps: 1 });
  assert.deepEqual(midTurn.messages.slice(2), all.slice(2), "notes may end in the middle of a turn");
  assert.equal(midTurn.gap, 0);
  const tight = fitContext(all, {}, 150).messages; // the last message alone does not fit
  assert.deepEqual(tight.map((m) => m.role), ["system", "user", "user", "toolResult", "assistant"]);
  assert.match(tight[3].content[0].text, /dropped/);
  const talk = Array.from({ length: 9 }, (_, i) => ({ role: "user", content: `${i}`.repeat(5_000) }));
  const words = fitContext([...talk, { role: "assistant", content: "x" }], { summary: "S", summarySteps: 9 }).messages[0].content[0].text;
  assert.ok(words.includes("- 8888") && words.includes("The newest of what") && !words.includes("- 4444"));
});
