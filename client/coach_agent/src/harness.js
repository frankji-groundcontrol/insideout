import { withoutWorn, worn } from "./asked.js";
import { addedQuestions, checkDraft, claims, linksIn, markedLines, markLine, pageOf, sentencesOf, strangeNumbers, unmarked } from "./checks.js";
import { FIELDS, fieldMenu } from "./fields.js";
import { GUIDES, TOPICS } from "./guide.js";
import { goesAhead, onlyAsks, opened, permitted, titlesFor, warnsOfDraft } from "./permission.js";
import { honest, twice } from "./reply.js";
import { plain } from "./reviewer.js";

/** After this many messages of the person a draft may leave topics open. */
export const PATIENCE = 5;
const ASK_AT_ONCE = 3;
const MENDS = 1; // chances to mend lines nobody said, before they are marked
const MAX_REFUSALS = 4; // of one section for one message: after that only steps are lost
const MAX_PAGE = 30_000; // characters of a cited page that a line is checked against
const MAX_FIELDS = 2; // each brings three questions

/** Words without any of these do not say "I do not know". */
const UNSURE = /\b(do ?n['’]?t|do not|does ?n['’]?t|not|no|never|haven['’]?t|can['’]?t|cannot|unsure|unknown|unclear|nobody|none|idk|dunno|decide|up to you|skip|later|hard to say|tbd|whatever|keine?|nicht|pas)\b|不|没|未|无|随便|你定|你来定|再说|看情况|先空着|ない|わから|모르/i;
/** A "fact" that says nobody knows it. */
const NO_FACT = /[?？]|\bunknown\b|\bnot (yet )?(known|said|sure|decided)\b|\bno idea\b|不知道|未知|不清楚|说不(上来|准|好)|没想过|未定/i;
/** Lets a question into a text that stands: they want one, or do not know something themselves. */
const LEAVES_OPEN = /\bopen (question|point|issue)|\b(assum|unsure|unknown|undecided|unclear|tbd)|(\b(not|no)|n['’]?t) (yet )?(know|sure|certain|decided|idea|clear)|\bto be (decided|confirmed)|待[^\s，。]{0,2}(确认|定|决)|未定|未知|假设|疑问|不(知道|清楚|确定)|没(想好|定|决定)|说不(准|好|上来)/i;
/** Takes up what the coach has just proposed. Keep it like `agrees` in server/internal/agent/browser_facts.go. */
const AGREES = /^\s*((yes|yep|yeah|sure|ok(ay)?|exactly|correct|agreed|sounds good|perfect)\b|(right|good|fine)([,.!]|\s*$)|(好|可以|同意|对|行|是|没错|嗯)[的啊呀吧了]*([\s，。,.!！、；]|$))|\b(go|happy) with (it|that)\b|我同意/i;

/**
 * What stands between the coach and a poor PRD: the facts the person gave, the
 * topics still open, and the rules a draft has to pass. The rules hold in code;
 * the coach only reads the reasons.
 */
export function createHarness({ api, prdId, conversationId, locale, prove }) {
  let state = { facts: [], reviewed: false, findings: [] };
  let guided = false; // the writing guide is among what the model still sees
  const attached = []; // the pictures of each of the person's messages
  let did = []; // what it did beside the sections for the newest message, in words
  let hurried = false; // the newest message tells the coach to write now
  let before = ""; // what the coach had said before it
  const granted = new Set(); // the sections it lets the coach change
  const denied = new Set(); // and those it does not
  const refusals = {}; // how often a draft of a section was refused for it
  const said = []; // the person's messages in this chat
  const told = []; // the coach's
  const talk = []; // the same, each with what the coach had said before
  const unsaid = {}; // how often a section came back for lines nobody said
  const read = []; // texts of other PRDs handed over, and proposals the person agreed to
  const pages = new Map(); // what was found and read on the web, by address
  const warned = new Set();
  const begun = new Set(); // sections that were empty when the coach began on them for the newest message

  const pictures = () => attached.flat();
  const of = (kind) => state.facts.filter((f) => f.kind === kind);
  const chosen = () => of("field").at(-1)?.text.split(" ").filter((n) => Object.hasOwn(FIELDS, n)) ?? null;
  const topics = () => [...TOPICS, ...(chosen() ?? []).flatMap((n) => FIELDS[n].topics)];
  const isKnown = ([name]) => of("said").some((f) => f.topic === name);
  const isUnknown = ([name]) => of("unknown").some((f) => f.topic === name);
  const missing = () => topics().filter((t) => !isKnown(t) && !isUnknown(t));
  const free = () => hurried || said.length >= PATIENCE;
  /** The newest message asks something and wants nothing written. */
  const asksOnly = () => onlyAsks(said.at(-1) ?? "") && !AGREES.test(said.at(-1));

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

  /** `last` is what the coach had said last. */
  function hear(text, images = [], last = "") {
    before = last;
    hurried = goesAhead(text);
    granted.clear();
    denied.clear();
    begun.clear();
    for (const section in refusals) delete refusals[section];
    if (last && last !== told.at(-1)) told.push(last);
    said.push(text);
    talk.push(`COACH: ${before.slice(-3_000)}\nAUTHOR: ${text}`);
    if (AGREES.test(text)) read.push(before);
    attached.push(images ?? []);
    did = [];
  }
  const unhear = () => (talk.pop(), said.pop(), attached.pop());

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
        if (fact.kind === "go") hurried = true;
        if (fact.kind !== "go" || !of("go").some((f) => f.quote === fact.quote)) await record(fact);
        kept++;
      } catch (e) {
        problems.push(`${n.topic}: ${e.message}`);
      }
    }
    if (problems.length) throw new Error(`noted ${kept}, but not:\n${problems.join("\n")}`);
    if (!kept) throw new Error("nothing noted: write TOPIC: the fact, and below it > their exact words");
    return `noted ${kept}\n\n${hurried && chosen() && !guided ? `${guide()}\n\n` : ""}${status()}\n`;
  }

  /** The fact to record, or an error that says how to put it. */
  function checkNote({ topic, id, body, quote }) {
    // "who: go" is said of a topic, but it settles none: they only want the text now.
    if (topic === "go" || /^go\s*([:：]|$)/i.test(body)) {
      quote ||= body.replace(/^go\s*[:：]/i, "").trim(); // "go: write it" without a line of its own
      if (!plain(quote) || !plain(said.at(-1)).includes(plain(quote))) throw new Error("that is not in their newest message, and an earlier one counts no longer");
      return { kind: "go", topic: "go", text: "", quote };
    }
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
      const strange = pictures().length ? [] : strangeNumbers(body, [quote, ...said, ...read]);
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
    did.push(`The coach chose the field for this PRD: ${names.join(", ")}.`);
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

  /** Splits the drafts into those the newest message asks for and the others, which get the reason as `refused`. */
  async function sorted(drafts, prd) {
    if (goesAhead(said.at(-1) ?? "")) opened(prd, before, titlesFor(locale)).forEach((s) => granted.add(s));
    const open = drafts.map((d) => d.section).filter((s) => !granted.has(s));
    if (open.length) for (const s of await permitted({ sections: open, prd, said: said.at(-1) ?? "", before, titles: titlesFor(locale), prove })) granted.add(s);
    open.forEach((s) => granted.has(s) || denied.add(s));
    return drafts.map((d) => (granted.has(d.section) ? d : { ...d, refused: unasked(d.section, prd) }));
  }

  /** An approved PRD goes back to draft with the first change: only once the person has heard that. */
  const mayEndApproval = () => warnsOfDraft(before);
  const stillApproved = (section) => `${section} was not written: this PRD is approved, and a change sets it back to draft. Tell the person both in one sentence, ask whether to make the change, and write once they agree.`;

  const unasked = (section, prd) => `${section} was not written: their newest message does not ask for that${prd.sections[section]?.trim() ? ", and the section holds text already" : ""}. Neither another draft nor a note changes that. Answer what they said. If writing it would help, offer that in one sentence with the section's name, and write once they agree.`;

  /**
   * Checks drafts, {section, markdown}, together. Resolves to them with `text`,
   * in which every plain line is proven or marked by us, or with `refused`.
   */
  async function proven(all, prd) {
    const looked = (await sorted(all, prd)).map((d) => (d.refused ? d : { ...d, refused: uninvited(d, prd) }));
    const checked = await backed(looked.filter((d) => !d.refused), prd);
    return looked.map((d) => (d.refused ? d : checked.shift()));
  }

  async function backed(drafts, prd) {
    const old = Object.values(prd.sections).flatMap((text) => unmarked(text ?? "")).flatMap((l) => [l, ...sentencesOf(l)]).map(plain);
    const lines = drafts.flatMap(({ section, markdown }) => claims(markdown).filter((l) => !old.includes(plain(l))).map((line) => ({ section, line })));
    const all = lines.length ? await prove({ lines, pictures: pictures(), material: material(prd, drafts.map((d) => d.markdown).join("\n")) }) : [];
    return drafts.map((draft) => {
      const { section, markdown } = draft;
      const mine = all.filter((l) => l.section === section);
      const bad = mine.filter((l) => l.why);
      if (bad.length && (unsaid[section] = (unsaid[section] ?? 0) + 1) <= MENDS) {
        refusals[section] = (refusals[section] ?? 0) + 1;
        return { ...draft, refused: `${section} was not written. The person did not say this:\n${bad.map(({ line, why }) => `- ${line.trim().slice(0, 160)}\n  not said: ${why}`).join("\n")}\nTake out what they did not say, or begin the line with "Proposed:" or [ASSUMPTION], or make it an OPEN QUESTION:. Leave the other lines as they are.` };
      }
      unsaid[section] = 0;
      return {
        ...draft,
        text: bad.reduce((text, { line }) => markLine(text, line), markdown),
        proof: mine.filter((l) => !l.why).map(({ line, quote }) => ({ line: line.trim(), quote, from: origin(quote, prd) })).filter((p) => p.from),
      };
    });
  }

  /** Whose words a quote is; the person sees them beside the line. Undefined for what is none of these, such as the coach's own. */
  function origin(quote, prd) {
    if (!plain(quote)) return undefined; // a picture carries the line
    const stands = (text) => plain(text).includes(plain(quote));
    if ([...said, ...state.facts.map((f) => f.quote)].some(stands)) return "you";
    const texts = Object.values(prd.sections).map((text) => text ?? "");
    if ([[prd.title, ...texts], [prd.title, ...texts.flatMap((text) => unmarked(text))]].some((all) => stands(all.join("\n")))) return "prd"; // it may run on from one to the next
    return [...pages.values()].some(stands) ? "page" : undefined;
  }

  /** The coach's answer, with what it states and nobody can back marked. `done` is what it did for it. */
  async function reply(answer, done) {
    const text = withoutWorn(answer, worn(told), said.at(-1) ?? "");
    const prd = await api("GET", `/prds/${prdId}`);
    const known = new Set([...pages.keys(), ...[...said, ...Object.values(prd.sections)].flatMap((t) => linksIn(t ?? "")).map(pageOf)]);
    return honest(text, (sentences) => twice(prove)({
      view: "chat", whole: text, pictures: pictures(), lines: sentences.map((line) => ({ line })),
      material: [material(prd, text), "# The PRD now, with its open questions", `Status: ${prd.status}. A change to the text of an approved PRD sets it back to draft.`, ...Object.entries(prd.sections).map(([k, v]) => `## ${k}\n${v || "(empty)"}`),
        "# Known and not known", status(), "# What the coach did for this answer", ...(done.length || did.length ? [...done, ...did] : ["nothing"])].join("\n"),
    }), known);
  }

  function ruled(section, markdown, prd) {
    const own = Object.values(prd.sections).flatMap((text) => unmarked(text ?? ""));
    const sources = [prd.title, ...own, ...said, ...read, ...state.facts.flatMap((f) => [f.text, f.quote])];
    return checkDraft(section, markdown, sources, { pictures: pictures().length > 0, pages, linked: Object.values(prd.sections) });
  }

  /** Why a change to a text that stands may not bring its open questions: nobody asked for them. */
  function uninvited({ section, markdown }, prd) {
    const was = prd.sections[section]?.trim() ?? "";
    if (!was) begun.add(section);
    const newest = said.at(-1) ?? "";
    if (begun.has(section) || LEAVES_OPEN.test(AGREES.test(newest) ? `${newest}\n${before}` : newest)) return undefined;
    const added = addedQuestions(markdown, was);
    // Unless a rule asks for the question: a goal that nobody gave a measure for.
    if (!added.length || ruled(section, added.reduce((text, q) => text.replace(q, ""), markdown), prd).must.length) return undefined;
    refusals[section] = (refusals[section] ?? 0) + 1;
    return `${section} was not written: they asked for a change to a text that stands, not for these open questions. Draft it again without them, and ask at most one of them in the chat:\n${added.map((q) => `- ${q}`).join("\n")}`;
  }

  /** Throws, with what to do, when the rules that need no model refuse the text. Returns a remark or "". */
  function admit(section, markdown, prd) {
    if (asksOnly() || denied.has(section)) throw new Error(unasked(section, prd));
    if (prd.status === "approved" && !mayEndApproval()) throw new Error(stillApproved(section));
    if (refusals[section] >= MAX_REFUSALS) throw new Error(`${section} was refused ${MAX_REFUSALS} times and stays as it is for this message. Do not draft it again: go on with the other sections, then tell the person that it is not written and what is missing for it.`);
    if (!chosen()) throw new Error(`first say which fields this product belongs to, with insideout field NAME...:\n${fieldMenu()}`);
    const open = missing().filter(([, , sections]) => sections.includes(section));
    if (open.length && !free()) {
      throw new Error(`too early to write ${section}. Still open:\n${list(open)}\nNote what the person already said about these (insideout note), or ask them. If they told you to write now, note that: go:, and their words.`);
    }
    if (!guided) throw new Error(`read this, then draft again:\n\n${guide()}`);
    const { must, should } = ruled(section, markdown, prd);
    const gaps = topics().filter((t) => !isKnown(t) && t[2][0] === section);
    const was = prd.sections[section]?.trim() ?? "";
    // A text that stands gets no question it did not have: they asked for one change.
    if (markedLines(markdown) < (was ? Math.min(gaps.length, markedLines(was)) : gaps.length)) {
      must.push(`These are not settled. Give each its own line, short: "OPEN QUESTION: the question (who could answer it)", or a guess marked [ASSUMPTION]:\n${list(gaps)}`);
    }
    const once = should.filter((s) => !warned.has(section + s));
    if (must.length || once.length) {
      once.forEach((s) => warned.add(section + s));
      refusals[section] = (refusals[section] ?? 0) + 1;
      throw new Error(`${section} was not written:\n${[...must, ...once].map((s) => `- ${s}`).join("\n")}`);
    }
    return should.length ? `Tell the person this is still weak: ${should.join(" ")}\n` : "";
  }

  /** Where the PRD stands: the model reads it before every reply. */
  function status() {
    const fields = chosen();
    const open = missing();
    const lines = asksOnly() ? ["Their newest message is a question: answer it. No section can be changed for it."] : [];
    if (goesAhead(said.at(-1) ?? "")) lines.push(`Their newest message is a plain go-ahead. Do what you had offered. If you had offered nothing, write the sections that are still empty, now, with an open question for what is not settled. It needs no go: note.${guided ? "" : " Before the first draft run insideout prd, insideout chat and insideout guide."}`);
    if (!fields) lines.push(`Field: not chosen yet. Choose with insideout field NAME...:\n${fieldMenu()}`);
    else lines.push(`Field: ${fields.join(", ") || "none"} (choose again if it does not fit the product)`);
    const facts = topics().flatMap(([name]) => of("said").filter((f) => f.topic === name));
    if (facts.length) lines.push("What the person said:", ...facts.map((f) => `- ${f.topic} #${f.id.slice(0, 4)}: ${f.text}`));
    const unknown = topics().filter(isUnknown);
    if (unknown.length) lines.push(`They could not answer: ${unknown.map(([name]) => `${name} ("${of("unknown").findLast((f) => f.topic === name).quote}")`).join("; ")}. Do not ask that again; it is an open question in the PRD.`);
    if (open.length) {
      const hurry = of("go").length > 0;
      lines.push(`Not settled yet, ${hurry ? "and they are in a hurry: ask only this one, not an idea of your own, and nothing when they are done" : `ask about the first ones next, at most ${ASK_AT_ONCE} at once`}:\n${list(hurry ? open.slice(0, 1) : open)}`);
      lines.push(free() ? "What is not settled does not hold you up: when they ask you to write, it goes in as an open question. Ask about it afterwards." : "Too early to write the sections that rest on these, unless their newest message tells you to write or to fill in the rest: then note go:, with those words, and write with open questions.");
      const again = worn(told);
      if (again.length) lines.push(`You asked these twice without an answer. Each is an open question of the PRD now: do not put it again, in no other words either. Ask about another topic, or nothing.\n${again.map((q) => `- ${q}`).join("\n")}`);
    } else lines.push("Every topic is settled. If their newest message asks you to write or agrees to your offer, write all sections that are still empty, now. If not, answer it and offer to write them. Once they are written, ask nothing more.");
    if (state.findings.length) {
      lines.push("The reviewer's open points. The person sees them; change the PRD for one only when they ask:", ...state.findings.map((f) => `- ${f.section}: ${f.issue}${f.suggestion ? ` Suggestion: ${f.suggestion}` : ""}`));
    }
    return lines.join("\n");
  }

  return {
    load, refresh, hear, unhear, note, choose, guide, admit, mayEndApproval, stillApproved, proven, reply, status,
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
  const text = `[Not typed by the person: where things stand, kept by the app.\n${status}]`;
  return [...messages.slice(0, at), { role: "user", content: [{ type: "text", text }], timestamp: 0 }, ...messages.slice(at)];
}
