import { checkDraft, markedLines, unmarked } from "./checks.js";
import { FIELDS, fieldMenu } from "./fields.js";
import { GUIDES, TOPICS } from "./guide.js";
import { plain } from "./reviewer.js";

/** After this many messages of the person a draft may leave topics open. */
export const PATIENCE = 5;
const ASK_AT_ONCE = 3;
const MAX_FIELDS = 2; // each brings three questions

/** A message without any of these cannot be the word for "I do not know". */
const UNSURE = /\b(do ?n['’]?t|do not|does ?n['’]?t|not|no|never|haven['’]?t|can['’]?t|cannot|unsure|unknown|unclear|nobody|none|idk|dunno)\b|不|没|未|无/i;

/**
 * What stands between the coach and a poor PRD: the facts the person gave, the
 * topics still open, and the rules a draft has to pass. The rules hold in code;
 * the coach only reads the reasons.
 */
export function createHarness({ api, prdId, conversationId }) {
  let state = { facts: [], reviewed: false, findings: [] };
  let guided = false; // the writing guide is among what the model still sees
  let pictures = false;
  const said = []; // the person's messages in this chat
  const read = []; // texts of other PRDs handed over
  const warned = new Set();

  const of = (kind) => state.facts.filter((f) => f.kind === kind);
  const chosen = () => of("field").at(-1)?.text.split(" ").filter((n) => Object.hasOwn(FIELDS, n)) ?? null;
  const topics = () => [...TOPICS, ...(chosen() ?? []).flatMap((n) => FIELDS[n].topics)];
  const isKnown = ([name]) => of("said").some((f) => f.topic === name);
  const isUnknown = ([name]) => of("unknown").some((f) => f.topic === name);
  const missing = () => topics().filter((t) => !isKnown(t) && !isUnknown(t));
  const free = () => of("go").length > 0 || said.length >= PATIENCE;

  async function load() {
    const [coaching, messages] = await Promise.all([
      api("GET", `/prds/${prdId}/coaching`),
      api("GET", `/conversations/${conversationId}/messages`),
    ]);
    state = coaching;
    for (const m of messages) if (m.role === "user") hear(m.content, m.images);
  }

  /** The person may have answered a finding or talked in another chat meanwhile. */
  const refresh = async () => (state = await api("GET", `/prds/${prdId}/coaching`));

  function hear(text, images = []) {
    said.push(text);
    pictures ||= images?.length > 0;
  }
  const unhear = () => said.pop();

  async function record(fact) {
    state = await api("POST", `/conversations/${conversationId}/facts`, { text: "", quote: "", ...fact });
  }

  /** Records what `insideout note` is given; see parseNotes. Good ones are kept when others fail. */
  async function note(text) {
    const problems = [];
    let kept = 0;
    for (const { topic, id, body, quote } of parseNotes(text)) {
      const kind = topic === "go" ? "go" : body === "?" ? "unknown" : "said";
      try {
        if (kind !== "go" && !topics().some(([name]) => name === topic)) throw new Error(`no such topic; use ${topics().map(([n]) => n).join(", ")}`);
        if (kind === "unknown" && !said.some((m) => UNSURE.test(m) && plain(m).includes(plain(quote)))) throw new Error("they did not say that they do not know this: ask them");
        const replaces = id && state.facts.find((f) => f.id.startsWith(id))?.id;
        if (id && !replaces) throw new Error(`no fact #${id}`);
        await record({ kind, topic, text: kind === "said" ? body : "", quote, ...(replaces && { replaces }) });
        kept++;
      } catch (e) {
        problems.push(`${topic}: ${e.message}`);
      }
    }
    if (problems.length) throw new Error(`noted ${kept}, but not:\n${problems.join("\n")}`);
    if (!kept) throw new Error("nothing noted: write TOPIC: the fact, and below it > their exact words");
    return `noted ${kept}\n\n${status()}\n`;
  }

  async function choose(names) {
    const known = names.filter((n) => Object.hasOwn(FIELDS, n));
    if (!names.length || (known.length !== names.length && names.join() !== "none")) throw new Error(`choose one or two fields:\n${fieldMenu()}`);
    if (names.length > MAX_FIELDS) throw new Error("choose at most two fields, the ones that matter most");
    await record({ kind: "field", topic: "field", text: names.join(" ") });
    return `${guide()}\n\n${status()}\n`;
  }

  function guide() {
    guided = true;
    return ["How to write each section:", ...Object.entries(GUIDES).map(([s, g]) => `## ${s}\n${g}`),
      ...(chosen() ?? []).map((n) => `## In this field: ${n}\n${FIELDS[n].good}`)].join("\n\n");
  }

  /** Throws, with what to do, unless `markdown` may go into the section. Returns a remark or "". */
  function admit(section, markdown, prd) {
    if (!chosen()) throw new Error(`first say which fields this product belongs to, with insideout field NAME...:\n${fieldMenu()}`);
    const open = missing().filter(([, , sections]) => sections.includes(section));
    if (open.length && !free()) {
      throw new Error(`too early to write ${section}. Still open:\n${list(open)}\nNote what the person already said about these (insideout note), or ask them. If they told you to write now, note that: go:, and their words.`);
    }
    if (!guided) throw new Error(`read this, then draft again:\n\n${guide()}`);
    const own = Object.values(prd.sections).flatMap((text) => unmarked(text ?? ""));
    const sources = [prd.title, ...own, ...said, ...read, ...state.facts.flatMap((f) => [f.text, f.quote])];
    const { must, should } = checkDraft(section, markdown, sources, { pictures });
    const gaps = topics().filter((t) => !isKnown(t) && t[2][0] === section);
    if (markedLines(markdown) < gaps.length) {
      must.push(`These are not settled. Give each its own line, short: "OPEN QUESTION: the question (who could answer it)", or a guess marked [ASSUMPTION]:\n${list(gaps)}`);
    }
    const once = should.filter((s) => !warned.has(section + s));
    if (must.length || once.length) {
      once.forEach((s) => warned.add(section + s));
      throw new Error(`${section} was not written:\n${[...must, ...once].map((s) => `- ${s}`).join("\n")}`);
    }
    return should.length ? `Tell the person this is still weak: ${should.join(" ")}\n` : "";
  }

  /** Where the PRD stands: the model reads it before every reply. */
  function status() {
    const fields = chosen();
    const open = missing();
    const lines = [];
    if (!fields) lines.push(`Field: not chosen yet. Choose with insideout field NAME...:\n${fieldMenu()}`);
    else lines.push(`Field: ${fields.join(", ") || "none"}`);
    const facts = topics().flatMap(([name]) => of("said").filter((f) => f.topic === name));
    if (facts.length) lines.push("What the person said:", ...facts.map((f) => `- ${f.topic} #${f.id.slice(0, 4)}: ${f.text}`));
    const unknown = topics().filter(isUnknown);
    if (unknown.length) lines.push(`They do not know: ${unknown.map(([name]) => name).join(", ")}. Do not ask again; an open question in the PRD.`);
    if (open.length) {
      lines.push(`Not settled yet, ask about the first ones next, ${of("go").length ? "only one, since they are in a hurry, and none when they are done" : `at most ${ASK_AT_ONCE} at once`}:\n${list(open)}`);
      lines.push(free() ? "You may write now; what is not settled goes in as an open question. Ask about it afterwards." : "Too early to write the sections that rest on these.");
    } else lines.push("Every topic is settled: write all sections that are still empty, now.");
    if (state.findings.length) {
      lines.push("The reviewer's open points. The person sees them; change the PRD for one only when they ask:", ...state.findings.map((f) => `- ${f.section}: ${f.issue}${f.suggestion ? ` Suggestion: ${f.suggestion}` : ""}`));
    }
    return lines.join("\n");
  }

  return {
    load, refresh, hear, unhear, note, choose, admit, status,
    sawOther: (texts) => read.push(...texts),
    /** The model no longer sees earlier output, so the guide is due again. */
    forgotGuide: () => (guided = false),
    fieldTopics: () => topics().slice(TOPICS.length),
    get coaching() { return state; },
    set coaching(next) { state = next; },
  };
}

const list = (topics) => topics.map(([name, question]) => `- ${name}: ${question}`).join("\n");

/**
 * Reads notes such as
 *   who: Nurses on hospital wards
 *   > nurses on wards, not everybody
 * "goal: ?" is a topic they cannot answer, "who #3f2a: ..." corrects that fact.
 */
export function parseNotes(text) {
  const notes = [];
  for (const line of text.split("\n")) {
    const start = /^\s*[-*]?\s*([a-zA-Z]+)(?:\s*#([0-9a-f]{4,}))?\s*[:：]\s*(.*)$/.exec(line);
    const last = notes.at(-1);
    if (/^\s*>/.test(line) && last) last.quote = `${last.quote}\n${line.replace(/^\s*>\s?/, "")}`.trim().replace(/^["“](.*)["”]$/s, "$1");
    else if (start) notes.push({ topic: start[1], id: start[2], body: start[3].trim(), quote: "" });
    else if (last && line.trim()) last.body = `${last.body} ${line.trim()}`.trim();
  }
  return notes;
}

/** The status as a message just before the person's newest one, which stays last. */
export function withStatus(messages, status) {
  const at = messages.findLastIndex((m) => m.role === "user");
  const text = `[Not typed by the person: where their PRD stands, kept by the app.\n${status}]`;
  return [...messages.slice(0, at), { role: "user", content: [{ type: "text", text }], timestamp: 0 }, ...messages.slice(at)];
}
