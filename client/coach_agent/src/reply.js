// The coach's answer in the chat: what it states as a fact has to be known, too.
import { linksIn, pageOf } from "./checks.js";

const HAN = /[\u4e00-\u9fff]/;
const GUESS = (sentence) => (HAN.test(sentence) ? "（这一点我没有依据）" : " *(I have nothing to back this up)*");
/** For an answer whose check failed: the person has to know. */
export const unchecked = (text) => `${text}\n\n${HAN.test(text) ? "（这条回答没能和你说过的话核对。）" : "*(I could not check this answer against what you told me.)*"}`;

/** The sentences that may state something: no heading or diagram. A question may take something for granted. */
export function statements(text) {
  return text.replace(/^[ \t]*```[\s\S]*?^[ \t]*```/gm, "").split("\n").flatMap((line) => {
    if (/^\s*#/.test(line) || /^[\s|:-]*$/.test(line)) return [];
    if (/^\s*\|/.test(line)) return [line.trim()];
    return line.replace(/^\s*(?:[-*+•>]|\d+[.)、])\s+/, "").split(/(?<=[.!?][*"”')]{0,3})\s+(?=\S)|(?<=[。！？][”"）*]{0,3})(?=\S)/);
  }).map((s) => s.trim()).filter((s) => /[\p{L}\p{N}]/u.test(s));
}

/**
 * The answer with every statement nobody can back marked as a guess, by code and
 * not by the coach. `prove` resolves to the lines without backing; `known` are
 * the addresses that were found or given.
 */
export async function honest(text, prove, known) {
  const said = statements(text);
  if (!said.length) return text;
  let bad;
  try {
    bad = (await prove(said)).filter((l) => l.why).map((l) => l.line);
  } catch {
    return unchecked(text);
  }
  const links = said.filter((s) => linksIn(s).some((l) => !known.has(pageOf(l))));
  return [...new Set([...bad, ...links])].reduce((t, s) => t.replace(s, () => (/^\|.*\|$/.test(s) ? `${s.slice(0, -1).trimEnd()}${GUESS(s)} |` : s + GUESS(s))), text);
}
