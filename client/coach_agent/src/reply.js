// The coach's answer in the chat: what it states as a fact has to be known, too.
import { linksIn, pageOf } from "./checks.js";

const HAN = /[\u4e00-\u9fff]/;
/** The mark behind a paragraph: `whole` when it holds nothing but guesses. */
const GUESS = (text, whole) => (HAN.test(text) ? (whole ? "（这一点我没有依据）" : "（其中有的地方我没有依据）") : whole ? " *(I have nothing to back this up)*" : " *(I cannot back up all of this)*");
/** Heads the material of a chat with pictures: only the coach has seen them. */
export const PICTURE = "# Pictures\nThe person attached a picture to this chat. The coach sees it and you do not. What the coach reads from it or says that it shows is held by the picture: free. So is every name, number, state and date it takes from there, also in a summary, in a judgement, or beside the PRD. Doubt only what cannot come from a picture.";
/** For an answer whose check failed: the person has to know. */
export const unchecked = (text) => `${text}\n\n${HAN.test(text) ? "（这条回答没能和你说过的话核对。）" : "*(I could not check this answer against what you told me.)*"}`;

/** Ends in a question mark, whatever closes behind it. */
export const isQuestion = (sentence) => /[?？][\s*_"”’')）\]]*$/.test(sentence);

/** The sentences of a text, without headings and diagrams. */
export function statements(text) {
  return text.replace(/^[ \t]*```[\s\S]*?^[ \t]*```/gm, "").split("\n").flatMap((line) => {
    if (/^\s*#/.test(line) || /^[\s|:-]*$/.test(line)) return [];
    if (/^\s*\|/.test(line)) return [line.trim()];
    return line.replace(/^\s*(?:[-*+•>]|\d+[.)、])\s+/, "").split(/(?<=[.!?][*"”')]{0,3})(?=\s+\S)|(?<=[。！？][”"）*]{0,3})(?=\S)/).reduce(joined, []);
  }).map((s) => s.trim()).filter((s) => /[\p{L}\p{N}]/u.test(s));
}

/** Puts a sentence back to the one before while a quotation or bracket is open. */
function joined(done, sentence) {
  const last = done.at(-1);
  if (last === undefined || closed(last)) return [...done, sentence];
  return [...done.slice(0, -1), last + sentence];
}
const count = (text, sign) => text.split(sign).length;
const closed = (text) => count(text, '"') % 2 === 1 && count(text, "“") <= count(text, "”") && count(text, "(") <= count(text, ")") && count(text, "（") <= count(text, "）");

/**
 * Has `prove` look twice: the first look is quick and doubts too much, so only
 * what a careful one doubts as well is marked. It cannot see a picture, so there
 * it gets what the coach read from it: the sentences nobody doubted.
 */
export const twice = (prove) => async (what) => {
  const first = await prove(what);
  const doubted = first.filter((l) => l.why);
  if (!doubted.length) return first;
  const seen = first.filter((l) => !l.why).map((l) => l.line);
  const material = what.material?.startsWith(PICTURE) ? `${what.material}\n# What the coach read from the picture\n${seen.join("\n")}` : what.material;
  return prove({ ...what, material, effort: "low", lines: doubted.map(({ line }) => ({ line })) }).catch(() => first);
};

/**
 * The answer with every paragraph that holds a statement nobody can back marked once at its end, by code and
 * not by the coach. `prove` resolves to the lines without backing; `known` are
 * the addresses that were found or given.
 */
export async function honest(text, prove, known) {
  const said = statements(text);
  const stated = said.filter((s) => !isQuestion(s)); // a question asks the person, who will say what is wrong in it
  if (!said.length) return text;
  let bad;
  try {
    bad = stated.length ? (await prove(stated)).filter((l) => l.why).map((l) => l.line) : [];
  } catch {
    return unchecked(text);
  }
  const links = said.filter((s) => linksIn(s).some((l) => !known.has(pageOf(l))));
  const guesses = [...new Set([...bad, ...links])];
  return text.split("\n").map((line) => {
    const all = statements(line);
    if (!all.some((s) => guesses.includes(s))) return line;
    const mark = GUESS(line, all.every((s) => guesses.includes(s)));
    return /\|\s*$/.test(line) ? `${line.trimEnd().slice(0, -1).trimEnd()}${mark} |` : line.trimEnd() + mark;
  }).join("\n");
}

/** The answer of a message that ran out of steps, by code: what stands in the PRD now and what does not. */
export function leftOff(wrote, empty, zh) {
  const names = (titles) => titles.map((title) => `**${title}**`).join(zh ? "、" : ", ");
  if (zh) return `这条消息的步骤用完了，我先停在这里。\n\n已写好：${names(wrote)}。${empty.length ? `\n\n还空着：${names(empty)}。说“继续”，我就接着写。` : ""}`;
  return `I ran out of steps for this message, so I stopped here.\n\nWritten: ${names(wrote)}.${empty.length ? `\n\nStill empty: ${names(empty)}. Say "go on" and I will write the rest.` : ""}`;
}
