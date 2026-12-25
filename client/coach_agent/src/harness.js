import { checkDraft, claims, linksIn, markedLines, markLine, pageOf, strangeNumbers, unmarked } from "./checks.js";
import { FIELDS, fieldMenu } from "./fields.js";
import { GUIDES, TOPICS } from "./guide.js";
import { honest } from "./reply.js";
import { plain } from "./reviewer.js";

/** After this many messages of the person a draft may leave topics open. */
export const PATIENCE = 5;
const ASK_AT_ONCE = 3;
const MENDS = 1; // chances to mend lines nobody said, before they are marked
const MAX_PAGE = 30_000; // characters of a cited page that a line is checked against
const MAX_FIELDS = 2; // each brings three questions

/** Words without any of these do not say "I do not know". */
const UNSURE = /\b(do ?n['’]?t|do not|does ?n['’]?t|not|no|never|haven['’]?t|can['’]?t|cannot|unsure|unknown|unclear|nobody|none|idk|dunno|decide|up to you|skip|later|hard to say|tbd|whatever|keine?|nicht|pas)\b|不|没|未|无|随便|你定|你来定|再说|看情况|先空着|ない|わから|모르/i;
/** A "fact" that says nobody knows it. */
const NO_FACT = /[?？]|\bunknown\b|\bnot (yet )?(known|said|sure|decided)\b|\bno idea\b|不知道|未知|不清楚|说不(上来|准|好)|没想过|未定/i;
/** Takes up what the coach has just proposed. Keep it like `agrees` in server/internal/agent/browser_facts.go. */
const AGREES = /^\s*((yes|yep|yeah|sure|ok(ay)?|exactly|correct|agreed|sounds good|perfect)\b|(right|good|fine)([,.!]|\s*$)|(好|可以|同意|对|行|是|没错|嗯)[的啊呀吧了]*([\s，。,.!！、；]|$))|\b(go|happy) with (it|that)\b|我同意/i;

/**
 * What stands between the coach and a poor PRD: the facts the person gave, the
 * topics still open, and the rules a draft has to pass. The rules hold in code;
 * the coach only reads the reasons.
 */
export function createHarness({ api, prdId, conversationId, prove }) {
  let state = { facts: [], reviewed: false, findings: [] };
  let guided = false; // the writing guide is among what the model still sees
  let pictures = false;
  const said = []; // the person's messages in this chat
  const talk = []; // the same, each with what the coach had said before
  const unsaid = {}; // how often a section came back for lines nobody said
  const read = []; // texts of other PRDs handed over, and proposals the person agreed to
  const pages = new Map(); // what was found and read on the web, by address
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
    messages.forEach((m, i) => m.role === "user" && hear(m.content, m.images, messages.slice(0, i).findLast((b) => b.role !== "user" && b.content)?.content));
  }

  /** The person may have answered a finding or talked in another chat meanwhile. */
  const refresh = async () => (state = await api("GET", `/prds/${prdId}/coaching`));

  /** `before` is what the coach had said last. */
  function hear(text, images = [], before = "") {
    said.push(text);
    talk.push(`COACH: ${before.slice(-3_000)}\nAUTHOR: ${text}`);
    if (AGREES.test(text)) read.push(before);
    pictures ||= images?.length > 0;
  }
  const unhear = () => (talk.pop(), said.pop());

  async function record(fact) {
    state = await api("POST", `/conversations/${conversationId}/facts`, { text: "", quote: "", ...fact });
  }

  /** Records what `insideout note` is given; see parseNotes. Good ones are kept when others fail. */
  async function note(text) {
    const problems = [];
    let kept = 0;
    // A new fact removes an old "unknown" on its topic, so what is unknown comes last.
    for (const n of parseNotes(text).sort((a, b) => /^[?？]/.test(a.body) - /^[?？]/.test(b.body))) {
      try {
        const fact = checkNote(n);
        if (fact.kind !== "go" || !of("go").some((f) => f.quote === fact.quote)) await record(fact);
        kept++;
      } catch (e) {
        problems.push(`${n.topic}: ${e.message}`);
      }
    }
    if (problems.length) throw new Error(`noted ${kept}, but not:\n${problems.join("\n")}`);
    if (!kept) throw new Error("nothing noted: write TOPIC: the fact, and below it > their exact words");
    return `noted ${kept}\n\n${status()}\n`;
  }

  /** The fact to record, or an error that says how to put it. */
  function checkNote({ topic, id, body, quote }) {
    // "who: go" is said of a topic, but it settles none: they only want the text now.
    if (topic === "go" || /^go\s*([:：]|$)/i.test(body)) return { kind: "go", topic: "go", text: "", quote };
    const kind = /^[?？]/.test(body) ? "unknown" : "said";
    if (!topics().some(([name]) => name === topic)) throw new Error(`no such topic; use ${topics().map(([n]) => n).join(", ")}`);
    if (kind === "unknown" && !(UNSURE.test(quote) && said.some((m) => plain(m).includes(plain(quote))))) throw new Error("they did not say that they do not know this: quote the words that say so, or ask them");
    if (kind === "said") {
      if (NO_FACT.test(body) && !warned.has(topic + body)) {
        warned.add(topic + body); // once: a real fact may hold such a word
        throw new Error(`write only the fact they gave. What they do not know is a line of its own, "${topic}: ?", with their words`);
      }
      // The first line of an idea rarely says more than "we" or a department.
      if (topic === "who" && plain(said[0] ?? "").includes(plain(quote)) && !warned.has("who")) {
        warned.add("who");
        throw new Error('is that one group a stranger could go and find? "We", "our team" or a department is not: ask who exactly has the problem, in which role or situation. If they did say it, note it again');
      }
      const strange = pictures ? [] : strangeNumbers(body, [quote, ...said, ...read]);
      if (strange.length) throw new Error(`they never said ${strange.join(", ")}`);
    }
    if (id && id.length < 4) throw new Error("copy the number behind # as the status shows it, or leave it out for a new fact");
    const replaces = id && state.facts.find((f) => f.id.startsWith(id))?.id;
    if (id && !replaces) throw new Error(`no fact #${id}`);
    return { kind, topic, text: kind === "said" ? body : "", quote, ...(replaces && { replaces }) };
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

  /** Everything a line may rest on. The coach's own notes are not part of it. */
  function material(prd, markdown) {
    const cited = [...new Set(linksIn(markdown).map(pageOf))].filter((l) => pages.has(l));
    return ["# The author's talk with the coach", ...talk,
      ...state.facts.filter((f) => f.quote).map((f) => `AUTHOR: ${f.quote}`),
      "# The PRD so far", prd.title, ...Object.values(prd.sections).flatMap((text) => unmarked(text ?? "")),
      ...read.map((text) => `# Shown to the author\n${text}`),
      ...cited.map((l) => `# Web page ${l}\n${pages.get(l).slice(0, MAX_PAGE)}`)].join("\n");
  }

  /**
   * Checks drafts, {section, markdown}, together. Resolves to them with `text`,
   * in which every plain line is proven or marked by us, or with `refused`.
   */
  async function proven(drafts, prd) {
    const old = Object.values(prd.sections).flatMap((text) => unmarked(text ?? "")).map(plain);
    const lines = drafts.flatMap(({ section, markdown }) => claims(markdown).filter((l) => !old.includes(plain(l))).map((line) => ({ section, line })));
    const all = lines.length ? await prove({ lines, material: material(prd, drafts.map((d) => d.markdown).join("\n")) }) : [];
    return drafts.map((draft) => {
      const { section, markdown } = draft;
      const mine = all.filter((l) => l.section === section);
      const bad = mine.filter((l) => l.why);
      if (bad.length && (unsaid[section] = (unsaid[section] ?? 0) + 1) <= MENDS) {
        return { ...draft, refused: `${section} was not written. The person did not say this:\n${bad.map(({ line, why }) => `- ${line.trim().slice(0, 160)}\n  not said: ${why}`).join("\n")}\nTake out what they did not say, or begin the line with "Proposed:" or [ASSUMPTION], or make it an OPEN QUESTION:. Leave the other lines as they are.` };
      }
      unsaid[section] = 0;
      return {
        ...draft,
        text: bad.reduce((text, { line }) => markLine(text, line), markdown),
        proof: mine.filter((l) => !l.why).map(({ line, quote }) => ({ line: line.trim(), quote, from: origin(quote, prd) })),
      };
    });
  }

  /** Whose words a quote is; the person sees them beside the line. */
  function origin(quote, prd) {
    const stands = (text) => plain(text).includes(plain(quote));
    if ([...said, ...state.facts.map((f) => f.quote)].some(stands)) return "you";
    return [prd.title, ...Object.values(prd.sections)].some(stands) ? "prd" : "page";
  }

  /** The coach's answer, with what it states and nobody can back marked. `done` is what it did for it. */
  async function reply(text, done) {
    const prd = await api("GET", `/prds/${prdId}`);
    const known = new Set([...pages.keys(), ...[...said, ...Object.values(prd.sections)].flatMap((t) => linksIn(t ?? "")).map(pageOf)]);
    return honest(text, (sentences) => prove({
      view: "chat", lines: sentences.map((line) => ({ line })),
      material: [material(prd, text), "# The PRD now, with its open questions", ...Object.entries(prd.sections).map(([k, v]) => `## ${k}\n${v || "(empty)"}`),
        "# Known and not known", status(), "# What the coach did for this answer", ...(done.length ? done : ["nothing"])].join("\n"),
    }), known);
  }

  /** Throws, with what to do, when the rules that need no model refuse the text. Returns a remark or "". */
  function admit(section, markdown, prd) {
    if (!chosen()) throw new Error(`first say which fields this product belongs to, with insideout field NAME...:\n${fieldMenu()}`);
    const open = missing().filter(([, , sections]) => sections.includes(section));
    if (open.length && !free()) {
      throw new Error(`too early to write ${section}. Still open:\n${list(open)}\nNote what the person already said about these (insideout note), or ask them. If they told you to write now, note that: go:, and their words.`);
    }
    if (!guided) throw new Error(`read this, then draft again:\n\n${guide()}`);
    const own = Object.values(prd.sections).flatMap((text) => unmarked(text ?? ""));
    const sources = [prd.title, ...own, ...said, ...read, ...state.facts.flatMap((f) => [f.text, f.quote])];
    const { must, should } = checkDraft(section, markdown, sources, { pictures, pages, linked: Object.values(prd.sections) });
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
    else lines.push(`Field: ${fields.join(", ") || "none"} (choose again if it does not fit the product)`);
    const facts = topics().flatMap(([name]) => of("said").filter((f) => f.topic === name));
    if (facts.length) lines.push("What the person said:", ...facts.map((f) => `- ${f.topic} #${f.id.slice(0, 4)}: ${f.text}`));
    const unknown = topics().filter(isUnknown);
    if (unknown.length) lines.push(`They could not answer: ${unknown.map(([name]) => `${name} ("${of("unknown").findLast((f) => f.topic === name).quote}")`).join("; ")}. Do not ask that again; it is an open question in the PRD.`);
    if (open.length) {
      const hurry = of("go").length > 0;
      lines.push(`Not settled yet, ${hurry ? "and they are in a hurry: ask only this one, not an idea of your own, and nothing when they are done" : `ask about the first ones next, at most ${ASK_AT_ONCE} at once`}:\n${list(hurry ? open.slice(0, 1) : open)}`);
      lines.push(free() ? "You may write now; what is not settled goes in as an open question. Ask about it afterwards." : "Too early to write the sections that rest on these.");
    } else lines.push("Every topic is settled: write all sections that are still empty, now. Once they are written, ask nothing more.");
    if (state.findings.length) {
      lines.push("The reviewer's open points. The person sees them; change the PRD for one only when they ask:", ...state.findings.map((f) => `- ${f.section}: ${f.issue}${f.suggestion ? ` Suggestion: ${f.suggestion}` : ""}`));
    }
    return lines.join("\n");
  }

  return {
    load, refresh, hear, unhear, note, choose, admit, proven, reply, status,
    sawOther: (texts) => read.push(...texts),
    /** A page of the web: its numbers count on a line that links to it. */
    sawPage: (link, text) => pages.set(pageOf(link), `${pages.get(pageOf(link)) ?? ""}\n${text}`),
    /** Only pages somebody chose may be opened: an address made up on the way could carry the person's text out. */
    mayOpen: (link) => [...pages.keys(), ...said.flatMap(linksIn).map(pageOf)].includes(pageOf(link)),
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
    const start = /^\s*[-*]?\s*([a-zA-Z]+)(?:\s*#(\S*?))?\s*[:：]\s*(.*)$/.exec(line);
    const last = notes.at(-1);
    if (/^\s*>/.test(line) && last) last.quote = `${last.quote}\n${line.replace(/^\s*>\s?/, "")}`.trim().replace(/^["“](.*)["”]$/s, "$1");
    else if (start) notes.push({ topic: start[1], id: start[2] || undefined, body: start[3].trim(), quote: "" });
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
