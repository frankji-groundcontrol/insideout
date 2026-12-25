import { Bash } from "just-bash/browser";

export const WORK = "/work/";
// Inside the server's bounds (store/agent_state.go), and small enough that one
// save fits a request.
const MAX_FILES = 100;
const MAX_FILE = 60_000;
const MAX_TOTAL = 500_000;
const MIN_QUOTE = 20; // characters; shorter lines are common to unrelated texts

/** The agent's shell, with the files saved for this conversation. */
export function createWorkspace(files, commands) {
  const bash = new Bash({
    customCommands: commands,
    cwd: "/work",
    files: { "/work/.keep": "", "/tmp/.keep": "", ...Object.fromEntries(Object.entries(files).map(([p, text]) => [WORK + p, text])) },
  });
  let saved = { ...files };
  const foreign = new Set(); // lines of other PRDs read in this visit

  /** Remembers other PRDs' text: a kept copy would be reused later with no link shown. */
  // shortcut: whole lines only, so a reworded copy passes; store sources per file if notes need them.
  function keepOut(texts) {
    for (const line of texts.join("\n").split("\n")) if (line.trim().length >= MIN_QUOTE) foreign.add(line.trim());
  }
  const quotesOther = (text) => foreign.size > 0 && text.split("\n").some((line) => foreign.has(line.trim()));

  /** What changed under /work since the last save, and what is not kept. */
  async function changes() {
    const now = {};
    const skipped = [];
    let total = 0;
    for (const path of bash.fs.getAllPaths().filter((p) => p.startsWith(WORK) && p !== "/work/.keep").sort()) {
      if (!(await bash.fs.lstat(path)).isFile) continue;
      const text = await bash.fs.readFile(path);
      const name = path.slice(WORK.length);
      const size = new TextEncoder().encode(text).length;
      if (size > MAX_FILE || total + size > MAX_TOTAL || Object.keys(now).length >= MAX_FILES || name.length > 200 || text.includes("\0") || quotesOther(text)) {
        skipped.push(name);
        continue;
      }
      total += size;
      now[name] = text;
    }
    const files = {};
    for (const name of new Set([...Object.keys(now), ...Object.keys(saved)])) {
      if (now[name] !== saved[name]) files[name] = now[name] ?? null;
    }
    return { files, skipped, markSaved: () => (saved = now) };
  }

  return { bash, changes, keepOut };
}
