import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { test } from "node:test";
import { SECTIONS } from "../src/commands.js";
import { onlyAsks, permitted, titlesFor } from "../src/permission.js";

test("a plain question is told from a request, without a model", () => {
  for (const text of ["Which section of this PRD is weakest right now? One short paragraph.", "Which sections of this PRD are still empty?", "Is the risk clear?", "哪一节最弱？", "目标清楚吗"]) assert.ok(onlyAsks(text), text);
  for (const text of ["Can you write the goals?", "Make it shorter, ok?", "Would you rewrite this?", "Nurses on wards", "Write it.", "能把目标写短一点吗？", "请补上风险？"]) assert.ok(!onlyAsks(text), text);
});

test("only words of the newest message permit a change, and text already there is asked about as such", async () => {
  let asked;
  const prove = async (what) => (asked = what).lines.map((l) => ({ ...l, quote: { goals: "write", users: "Shall I write the users?", risks: "" }[l.section] }));
  const got = await permitted({ sections: ["goals", "users", "risks"], prd: { sections: { goals: "Old" } }, said: "Write the goals", before: "Shall I write the users?", titles: titlesFor("en-US"), prove });
  assert.deepEqual(got, ["goals"]);
  assert.equal(asked.view, "ask");
  assert.deepEqual(asked.lines.map((l) => l.line), ['The author asks to change the text that stands in "Goals & Success Metrics".', 'The author asks to write "Target Users & Personas", which is empty.', 'The author asks to write "Risks & Open Questions", which is empty.']);
});

test("the coach calls the sections what the page calls them", async () => {
  for (const [locale, file] of [["en-US", "en_prd"], ["zh-CN", "zh_prd"]]) {
    const words = await readFile(new URL(`../../lib/l10n/${file}.dart`, import.meta.url), "utf8");
    for (const s of SECTIONS) assert.equal(new RegExp(`'prd\\.sections\\.${s}':\\s*'([^']*)'`).exec(words)?.[1], titlesFor(locale)[s]);
  }
});
