/** Roughly how much history one model call carries, in characters. */
// shortcut: characters, not tokens, so Chinese history costs more; count tokens if the model starts refusing long chats.
export const MAX_CONTEXT = 120_000;
/** How much of what the person said is repeated word for word beside the notes. */
const MAX_WORDS = 20_000;

const DROPPED = "[old output dropped; run the command again if you need it]";

const sizeOf = (m) => JSON.stringify(m.content).length;

/**
 * The newest messages that fit, always from a user message on and never without
 * the last one. Old tool output goes first. In place of the older ones stand the
 * notes and the person's own words. `gap` counts the messages that are in
 * neither the notes nor the result.
 */
export function fitContext(messages, { summary = "", summarySteps = 0 } = {}, max = MAX_CONTEXT) {
  const system = messages.filter((m) => m.role === "system");
  const all = messages.filter((m) => m.role !== "system");
  let rest = all.slice(summarySteps);
  if (rest.reduce((n, m) => n + sizeOf(m), 0) > max) {
    const last = rest.findLastIndex((m) => m.role === "user");
    rest = rest.map((m, i) => (i < last ? withoutOutput(m) : m));
  }
  const kept = [];
  let size = 0;
  let boundary = 0; // how many of kept, counted from the end, start at a user message
  for (const m of rest.reverse()) {
    size += sizeOf(m);
    if (size > max && boundary > 0) break;
    kept.push(size > max ? withoutOutput(m) : m);
    if (m.role === "user") boundary = kept.length;
  }
  // Notes may end in the middle of a turn: then all of what follows them is kept.
  const newest = kept.slice(0, size > max && boundary ? boundary : kept.length).reverse();
  const older = all.slice(0, all.length - newest.length);
  const gap = older.length - summarySteps;
  return { messages: [...system, ...(older.length ? [note(summary, gap, older)] : []), ...newest], gap };
}

const withoutOutput = (m) => (m.role === "toolResult" ? { ...m, content: [{ type: "text", text: DROPPED }] } : m);

function note(summary, gap, older) {
  const lines = ["[Not typed by the person just now: this conversation is long, so its older messages are not shown to you."];
  if (summary) lines.push("Notes made of them:", "", summary, "");
  const { words, all } = spoken(older);
  if (words.length) {
    lines.push(`${all ? "What" : "The newest of what"} the person said in them, word for word, oldest first. It counts over the notes:`, "");
    lines.push(...words.map((w) => `- ${w}`), "");
  }
  if (summary && gap) lines.push("Some of your own replies after those notes are not shown either.");
  lines.push("If you need something that is missing here, search the whole chat first: insideout chat | grep -i WORD. The newest messages follow.]");
  return { role: "user", content: [{ type: "text", text: lines.join("\n") }], timestamp: 0 };
}

/** The person's newest messages among `messages`, as far as they fit. */
function spoken(messages) {
  const said = messages.filter((m) => m.role === "user").map(saidIn);
  let size = 0;
  const words = said.slice(said.findLastIndex((w) => (size += w.length) > MAX_WORDS) + 1);
  return { words, all: words.length === said.length };
}

/** The text of a message, naming its pictures: for notes and quotes, which cannot hold them. */
export const saidIn = (m) => [textOf(m), m.images?.length && `[${m.images.length} picture(s)]`].filter(Boolean).join(" ");

/** The text of a message, without its tool calls and thinking. */
export const textOf = (m) =>
  typeof m.content === "string" ? m.content : m.content.filter((c) => c.type === "text").map((c) => c.text).join("\n");
