// Checks a draft in code, so that they hold whatever the model thinks of its text.
import { numbersIn, statedNumbers } from "./numbers.js";

const GAP = /ASSUMPTION|OPEN QUESTION|假设|待确认|待定/i;
/** Also what the coach proposes itself: nobody should take it for the person's word. */
const MARK = new RegExp(`${GAP.source}|\\bPROPOSED\\b|\\bcheck:|(?:建议|检查)[:：]`, "i");
const EVERYONE = /\b(everyone|everybody|anyone|anybody|all (users|people|kinds of people))\b|所有人|每个人|任何人|所有用户/i;
const VAGUE = /\b(fast|quick(ly)?|eas(y|ily)|simple|simply|intuitive(ly)?|seamless(ly)?|user[- ]friendly|robust|efficient(ly)?|smooth(ly)?)\b|快速|简单|易用|方便|友好|流畅|高效|直观|便捷/gi;
// "One", "every" and 一个 count nothing, and 十分 mostly means "very".
const MEASURE = /\d|(?!一个|十分(?!钟))[一二两三四五六七八九十百千万半]+\s*[个次天周月年分小秒成倍人份条页%％]|\b(two|three|four|five|six|seven|eight|nine|ten|half|twice|none|no longer|zero|never)\b|\bno \w+ (has|have|needs?)\b|每[次天周月年]|不再|全部|没有/i;
/** Between two sentences, also when a quotation or bracket closes behind the first; not in `"why?" they ask`. */
const BREAK = /(?<=[.!?][*"”')]{0,3})(?=\s+[^\s\p{Ll}])|(?<=[。！？][”"）*]{0,3})(?=\S)/u;
const LIST = /^\s*(?:[-*+•]|\d+[.)、])\s+/;
/** A web address, without the bracket or full stop behind it. */
const LINK = /https?:\/\/[^\s<>()[\]"'，。；）】]+[^\s<>()[\]"'，。；）】.,;:!?]/g;
export const linksIn = (text) => text.match(LINK) ?? [];
/** The same page, however it was linked. */
export const pageOf = (link) => link.replace(/#.*$/, "").replace(/\/$/, "");

// A mark in the middle of a line covers what follows it, not the statement before.
const pieces = (markdown) => markdown.replace(/([.!?。！？；;][)"”）]?)\s*(?=(?:\*\*)?(?:OPEN QUESTION|Proposed|Check:|待确认|建议[:：]|检查[:：]))/g, "$1\n");

/** The lines that claim something: not marked, nor under a heading or lead-in that is. */
export function unmarked(markdown, mark = MARK) {
  let section = false, lead = null;
  return pieces(markdown).split("\n").filter((line) => {
    if (/^\s*```/.test(line)) return false;
    const marked = mark.test(line);
    if (/^\s*(#|\*\*[^*]+\*\*:?\s*$)/.test(line)) [section, lead] = [marked, null];
    else if (!line.trim()) return false;
    else {
      const indent = line.search(/\S/), item = LIST.test(line);
      // A lead-in reaches as far as its list or what is indented below it.
      if (lead && !(indent > lead.indent || (item && !lead.item))) lead = null;
      if (!lead?.marked && /[:：]\s*$/.test(line)) lead = { indent, item, marked };
    }
    return !section && !lead?.marked && !marked;
  });
}

/** How many lines are marked as a guess or an open question. */
export const markedLines = (markdown) => pieces(markdown).split("\n").filter((l) => l.trim()).length - unmarked(markdown, GAP).length;

/**
 * The open questions `markdown` has beyond those of `was`. One that was only put
 * in other words takes the place of the old one.
 */
export function addedQuestions(markdown, was) {
  const open = (text) => {
    const stated = unmarked(text, /OPEN QUESTION|待确认|待定/i);
    return pieces(text).split("\n").filter((l) => l.trim() && !/^\s*(#|```)/.test(l) && !stated.includes(l)).map((l) => l.trim());
  };
  const [now, old] = [open(markdown), open(was)];
  const fresh = now.filter((l) => !old.includes(l));
  return fresh.length > old.filter((l) => !now.includes(l)).length ? fresh : [];
}

// What holds digits but states no number: the count of a line or a table row, a
// name such as TLS1.3, a reference such as "story 3".
const withoutNames = (line) => line
  .replace(LINK, " ")
  .replace(/^\s*(#+\s*)?(\*\*)?[A-Za-z]{0,3}\d+[.):、：](?!\d)\s*/, "").replace(/^\s*\|\s*\d+\s*\|/, "|")
  .replace(/\b(stor(y|ies)|steps?|requirements?|goals?|risks?|phase|version)\s+#?\d+/gi, " ").replace(/(故事|步骤|需求|目标|第)\s*\d+/g, " ")
  .replace(/[A-Za-z][\w-]*\d[\w-]*(\.\d+)*/g, " ");

/**
 * Numbers of the draft that stand in none of `sources`. A line that links to a
 * page read on the web (`pages`, by address) may also use that page's numbers.
 */
export function strangeNumbers(markdown, sources, pages = new Map()) {
  const year = new Date().getFullYear();
  const known = numbersIn(sources.join("\n")).add(year).add(year + 1);
  const strange = [];
  for (const line of unmarked(markdown)) {
    const cited = numbersIn(linksIn(line).map((l) => pages.get(pageOf(l)) ?? "").join("\n"));
    for (const [n, values] of statedNumbers(withoutNames(line))) if (!values.some((v) => known.has(v) || cited.has(v))) strange.push(n);
  }
  return [...new Set(strange)];
}

/**
 * What is wrong with the draft of one section. `must` has to be mended or
 * marked; `should` is said once. Each entry says what to do. A number may come
 * from a picture, which code cannot read. `linked` are more texts whose links may be used.
 */
export function checkDraft(section, markdown, sources, { pictures = false, pages = new Map(), linked = [] } = {}) {
  const must = [], should = [];
  const lines = unmarked(markdown);
  const strange = strangeNumbers(markdown, sources, pages);
  if (strange.length) (pictures ? should : must).push(`The person never gave these numbers: ${strange.join(", ")}. Remove them, or mark the line [ASSUMPTION]. A number from the web needs the link to its page on the same line, and the page has to say it.`);
  const known = new Set([...pages.keys(), ...[...sources, ...linked].flatMap((text) => linksIn(text ?? "")).map(pageOf)]);
  const unread = linksIn(markdown).filter((l) => !known.has(pageOf(l)));
  if (unread.length) must.push(`Nobody gave or found these links: ${unread.join(", ")}. Remove them, or search the web and use what you find.`);
  if (section === "users" && lines.some((l) => EVERYONE.test(l) && !/\b(not|never|no)\b|不是|并非|不面向/i.test(l))) {
    must.push('"Everyone" is no user group. Name the one group that needs it first, or mark it OPEN QUESTION:.');
  }
  const measured = (l) => MEASURE.test(l.replace(LINK, "").replace(LIST, ""));
  if (section === "goals" && !GAP.test(markdown) && !lines.some(measured)) {
    must.push("No goal can be measured. Add the measure the person gave, or a line that begins OPEN QUESTION: and says what to find out.");
  }
  if (["goals", "requirements", "constraints"].includes(section)) {
    const vague = lines.filter((l) => !measured(l)).flatMap((l) => l.match(VAGUE) ?? []);
    if (vague.length) should.push(`Nobody can check these words: ${[...new Set(vague.map((w) => w.toLowerCase()))].join(", ")}. Say what one would see or measure instead.`);
  }
  return { must, should };
}

const HEADING = /^\s*(#|\*\*[^*]+\*\*:?\s*$)/;
/** The sentences of a line; one with an open quotation or bracket goes on with the next. */
export const sentencesOf = (line) => line.split(BREAK).reduce(joined, []);
function joined(done, sentence) {
  const last = done.at(-1);
  if (last === undefined || closed(last)) return [...done, sentence];
  return [...done.slice(0, -1), last + sentence];
}
const count = (text, sign) => text.split(sign).length;
const closed = (text) => count(text, '"') % 2 === 1 && count(text, "“") <= count(text, "”") && count(text, "(") <= count(text, ")") && count(text, "（") <= count(text, "）");

/**
 * What has to be proven: each unmarked line that states something, and each diagram as a whole. A
 * paragraph goes by sentences: one that nobody said must not cast doubt on the person's own beside it.
 */
export function claims(markdown) {
  const diagrams = markdown.match(/^[ \t]*```[\s\S]*?^[ \t]*```/gm) ?? [];
  const text = diagrams.reduce((t, d) => t.replace(d, () => ""), markdown);
  return [
    ...unmarked(text).filter((l) => !HEADING.test(l) && /[\p{L}\p{N}]/u.test(l.replace(/^\s*\d+[.)、]/, "")) && !/^.{0,40}[:：]\s*$/.test(l)).flatMap((l) => (/^\s*([-*+•|>]|\d+[.)、])/.test(l) ? [l] : sentencesOf(l).map((s) => s.trim()))),
    // A diagram is marked by the line above it.
    ...diagrams.filter((d) => !MARK.test(markdown.slice(0, markdown.indexOf(d)).trimEnd().split("\n").at(-1))),
  ];
}

/** Puts a mark on `line` of the text: whatever else fails, it does not pass for the person's word. A sentence gets a line of its own. */
export function markLine(markdown, line) {
  const mark = /[\u4e00-\u9fff]/.test(line) ? "[假设]" : "[ASSUMPTION]";
  const marked = /^\s*```/.test(line) ? `\n${mark}\n${line}` : line.replace(/^(\s*(?:(?:[-*+•]|\d+[.)、])\s+|\|\s*|>\s*)?)/, `$1${mark} `);
  const at = markdown.indexOf(line);
  if (at < 0) return markdown;
  const before = markdown.slice(0, at).replace(/([^\s])[ \t]*$/, "$1\n");
  const after = markdown.slice(at + line.length).replace(/^[ \t]*(?=\S)/, "\n");
  return before + marked + after;
}
