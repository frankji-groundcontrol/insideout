import assert from "node:assert/strict";
import { test } from "node:test";
import { addedQuestions, checkDraft, claims, markedLines, markLine, strangeNumbers, unmarked as unmarkedOf } from "../src/checks.js";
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

test("a number counts however the person put it", () => {
  const ok = (draft, ...said) => assert.deepEqual(strangeNumbers(draft, said), [], `${draft} | ${said}`);
  ok("50% of them, 30 minutes", "half of them, half an hour");
  ok("30%", "三成");
  ok("25000 元", "两万五");
  ok("150 people, 24 eggs", "a hundred and fifty people, two dozen eggs");
  ok("2,000,000 users, 300000000", "2 million users, 3亿");
  ok("closes at 18:00", "until 6 pm");
  ok(`by ${new Date().getFullYear() + 1}`, "");
  ok("| 7 | swap |\nsee story 3，故事 4\nTLS1.3", "");
  assert.deepEqual(strangeNumbers("Twenty nurses, a hundred beds\n十二天内，三成员工，十分重要，万一", ["none"]), ["Twenty", "hundred", "十二", "三"]);
});

test("a paragraph is proven by sentences: only the one that nobody said is marked", () => {
  const text = "Shops use paper. Nobody is reminded. They lose 2 a day.\n- One. Two.\n\n预约靠纸本。没人提醒。";
  assert.deepEqual(claims(text), ["Shops use paper.", "Nobody is reminded.", "They lose 2 a day.", "- One. Two.", "预约靠纸本。", "没人提醒。"]);
  assert.equal(markLine(markLine(text, "Nobody is reminded."), "没人提醒。"), "Shops use paper.\n[ASSUMPTION] Nobody is reminded.\nThey lose 2 a day.\n- One. Two.\n\n预约靠纸本。\n[假设] 没人提醒。");
});

test("a mark covers what follows it and the list below it, no more", () => {
  assert.equal(markedLines("- Must: a nurse can offer a shift. OPEN QUESTION: who approves?"), 1);
  assert.deepEqual(strangeNumbers("Must: 40 swaps a day. Check: try 41", []), ["40"]);
  assert.deepEqual(strangeNumbers("Open:\nOPEN QUESTIONS:\n- 41?\n  - 42?\n\n43 nurses\n- OPEN QUESTION, who pays:\n  - 44\n- 45", []), ["43", "45"]);
  assert.deepEqual(unmarkedOf("建议：先问三位护士长。\n护士换班。待确认：谁批准？"), ["护士换班。"]);
});

test("a goal is measured by more than a list number, one or very", () => {
  const must = (text) => checkDraft("goals", text, []).must.length;
  assert.deepEqual([must("1. Better care"), must("One app for every nurse"), must("一个十分好的应用"), must("No ward has a gap"), must("全部班次有人")], [1, 1, 1, 0, 0]);
});

test("a number or link from the web needs a page that was read and says so", () => {
  const pages = new Map([["https://a.example/law", "Goods can be sent back within 14 days."]]);
  const must = (text, options) => checkDraft("constraints", text, ["the shop"], { pages, ...options }).must.length;
  assert.equal(must("Returns within 14 days ([law](https://a.example/law/#art9))."), 0);
  assert.equal(must("Returns within 30 days ([law](https://a.example/law))."), 1);
  assert.equal(must("Returns within 14 days."), 1);
  assert.equal(must("Returns are free ([law](https://a.example/other))."), 1);
  assert.equal(must("OPEN QUESTION: does https://made.example/up hold?"), 1);
  assert.equal(must("Returns are free (https://b.example/x).", { linked: ["see https://b.example/x"] }), 0);
});

test("notes give a topic, a fact and the words behind it", () => {
  assert.deepEqual(parseNotes("- who: Nurses\n  on wards\n> \"only nurses\"\nrisk：?\n> 不知道\ngo:\n> write it\nwho #3f2a: Head nurses\n> the head: she decides"), [
    { topic: "who", id: undefined, body: "Nurses on wards", quote: "only nurses" },
    { topic: "risk", id: undefined, body: "?", quote: "不知道" },
    { topic: "go", id: undefined, body: "", quote: "write it" },
    { topic: "who", id: "3f2a", body: "Head nurses", quote: "the head: she decides" },
  ]);
  assert.deepEqual(parseNotes("who #: Nurses\n> x\nwho #a1: Doctors\n> y").map((n) => n.id), [undefined, "a1"]);
});

test("every section has a guide, and every topic a name the server takes and real sections", () => {
  assert.deepEqual(Object.keys(GUIDES), SECTIONS);
  for (const [name, , sections] of [...TOPICS, ...Object.values(FIELDS).flatMap((f) => f.topics)]) {
    assert.match(name, /^[a-zA-Z]{1,40}$/);
    assert.ok(sections.length && sections.every((s) => SECTIONS.includes(s)), name);
  }
});

test("every kind of line can be marked, and then counts as marked", () => {
  for (const text of ["- **Must:** a mail", "1. Someone waits", "| Nurse | waits |", "Plain. OPEN QUESTION: when?", "  * deeper", "> quoted"]) {
    const [line, ...more] = claims(text);
    assert.ok(line && !more.length, text);
    assert.deepEqual(claims(markLine(text, line)), [], text);
  }
  assert.equal(markLine("- 护士顶班", "- 护士顶班"), "- [假设] 护士顶班");
  assert.deepEqual(claims("# Title\n**Head**\nMust:\n|---|---|\n2. Proposed: a mail"), []);
});

test("a new open question is told from one that stood there or was put in other words", () => {
  const was = "In 5 days.\n- OPEN QUESTION: who pays?";
  assert.deepEqual(addedQuestions("In 2 days. OPEN QUESTION: from when?\n- OPEN QUESTION: who pays?", was), ["OPEN QUESTION: from when?"]);
  assert.deepEqual(addedQuestions("In 2 days.\n- OPEN QUESTION: who bears the cost?", was), []);
  assert.deepEqual(addedQuestions("2 天内到账。待确认：从何时起算？", "5 天内到账。"), ["待确认：从何时起算？"]);
});
