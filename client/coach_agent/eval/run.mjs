// Plays every scenario with the real coach, server and model, then grades it.
//   API=http://127.0.0.1:PORT node eval/run.mjs OUT_DIR [scenario ...]
// It creates accounts and spends model calls: only point it at a test server.
import { execFile } from "node:child_process";
import { mkdir, readFile, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { SCENARIOS } from "./scenarios.mjs";

const PARALLEL = 4;
const [out, ...only] = process.argv.slice(2);
if (!out || !process.env.API) throw new Error("usage: API=http://127.0.0.1:PORT node eval/run.mjs OUT_DIR [scenario ...]");
await mkdir(out, { recursive: true });

// One process each: the coach replaces the global fetch.
const play = fileURLToPath(new URL("./play.mjs", import.meta.url));
const queue = SCENARIOS.filter((s) => !only.length || only.includes(s.id)).map((s) => s.id);
const ids = [...queue];
await Promise.all(Array.from({ length: PARALLEL }, async () => {
  for (let id; (id = queue.shift()); ) {
    await promisify(execFile)(process.execPath, [play, id, `${out}/${id}.json`], { timeout: 900_000 })
      .then(() => console.log(`played ${id}`), (e) => console.log(`FAILED ${id}: ${(e.stderr || e.message).trim().slice(-300)}`));
  }
}));

const results = (await Promise.all(ids.map((id) => readFile(`${out}/${id}.json`, "utf8").then(JSON.parse, () => null)))).filter(Boolean);
const sum = (list, pick) => list.reduce((n, r) => n + pick(r), 0);
const facts = results.flatMap((r) => Object.entries(r.facts).map(([topic, v]) => ({ topic, ...v })));
const share = (list, key) => `${Math.round((100 * list.filter((x) => x[key]).length) / list.length)}%`;
const topics = [...new Set(facts.map((x) => x.topic))];
const report = [
  `scenarios played: ${results.length} of ${ids.length}`,
  `hidden facts the coach got: ${share(facts, "told")}   (in the PRD: ${share(facts, "inPrd")})`,
  ...topics.map((t) => `  ${t.padEnd(8)} got ${share(facts.filter((x) => x.topic === t), "told")}`),
  `invented claims: ${sum(results, (r) => r.invented.length)} (${(sum(results, (r) => r.invented.length) / results.length).toFixed(1)} per PRD)`,
  `questions asked: ${(sum(results, (r) => r.questions) / results.length).toFixed(1)} per chat, in ${(sum(results, (r) => r.turns) / results.length).toFixed(1)} replies`,
  `empty sections: ${(sum(results, (r) => r.empty.length) / results.length).toFixed(1)} per PRD`,
  `seconds per reply: ${(sum(results, (r) => r.seconds) / sum(results, (r) => r.turns)).toFixed(0)}`,
].join("\n");
await writeFile(`${out}/report.txt`, `${report}\n`);
console.log(report);
