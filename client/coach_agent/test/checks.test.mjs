import assert from "node:assert/strict";
import { test } from "node:test";
import { checkDraft, markedLines, strangeNumbers } from "../src/checks.js";
import { SECTIONS } from "../src/commands.js";
import { FIELDS } from "../src/fields.js";
import { GUIDES, TOPICS } from "../src/guide.js";
import { parseNotes } from "../src/harness.js";

test("numbers count as given in digits, words and Chinese", () => {
  const said = ["about twenty-five people, two hundred a day, 1,200 euros, 2k items", "每月十四次，三百人，两万元，1.5万"];
  assert.deepEqual(strangeNumbers("1. 25 people\n2. 200 a day, 1200 euros, 2000 items\n14 次，300 人，20000 元，15000", said), []);
  assert.deepEqual(strangeNumbers("30 people\n[ASSUMPTION] 77\n## OPEN QUESTION\n- 88 of them\n```mermaid\nA-->|99| B\n```\nUse COVID-19 tests", said), ["30"]);
});

test("a goal needs a measure, users a group, and vague words are said once", () => {
  const must = (section, text) => checkDraft(section, text, []).must.length;
  assert.deepEqual([must("goals", "Better care"), must("goals", "OPEN QUESTION: how many?"), must("goals", "没有一次漏班，每月统计")], [1, 0, 0]);
  assert.deepEqual([must("users", "For everyone"), must("users", "Nurses, not everyone"), must("users", "面向所有人")], [1, 0, 1]);
  assert.match(checkDraft("requirements", "It is Fast and easy", []).should[0], /fast, easy/);
  assert.deepEqual(checkDraft("requirements", "Fast: a page opens within two seconds", ["two"]).should, []);
  assert.equal(checkDraft("goals", "from 14 to 5", [], { pictures: true }).must.length, 0);
  assert.deepEqual(strangeNumbers("Proposed: try 9 hours", []), []);
  assert.equal(markedLines("Proposed: x\nFine\nOPEN QUESTION: who pays?\n\n[ASSUMPTION] x"), 2);
});

test("notes give a topic, a fact and the words behind it", () => {
  assert.deepEqual(parseNotes("- who: Nurses\n  on wards\n> \"only nurses\"\nrisk：?\n> 不知道\ngo:\n> write it\nwho #3f2a: Head nurses\n> the head: she decides"), [
    { topic: "who", id: undefined, body: "Nurses on wards", quote: "only nurses" },
    { topic: "risk", id: undefined, body: "?", quote: "不知道" },
    { topic: "go", id: undefined, body: "", quote: "write it" },
    { topic: "who", id: "3f2a", body: "Head nurses", quote: "the head: she decides" },
  ]);
});

test("every section has a guide, and every topic a name the server takes and real sections", () => {
  assert.deepEqual(Object.keys(GUIDES), SECTIONS);
  for (const [name, , sections] of [...TOPICS, ...Object.values(FIELDS).flatMap((f) => f.topics)]) {
    assert.match(name, /^[a-zA-Z]{1,40}$/);
    assert.ok(sections.length && sections.every((s) => SECTIONS.includes(s)), name);
  }
});
