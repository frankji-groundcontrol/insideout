// The coach's questions: one that got no answer twice is an open question of the PRD, not one for the person.
import { isQuestion, statements } from "./reply.js";

const TIMES = 2;
const SAME = 0.55; // the share of the shorter question's words that the other one holds
/** The person wants to hear what is missing. */
const WANTED = /\b(questions?|ask|need|know|missing|open|unanswered|left|next)\b|问|缺|需要|还差|下一步/i;

/** Its longer words, and the pairs of its Chinese characters. */
const wordsOf = (text) => new Set([
  ...(text.toLowerCase().match(/[\p{L}\p{N}]{4,}/gu) ?? []).filter((w) => !/\p{Script=Han}/u.test(w)),
  ...(text.match(/\p{Script=Han}+/gu) ?? []).flatMap((run) => Array.from({ length: run.length - 1 }, (_, i) => run.slice(i, i + 2))),
]);

export function sameQuestion(a, b) {
  const [few, many] = [wordsOf(a), wordsOf(b)].sort((x, y) => x.size - y.size);
  return few.size >= 4 && [...few].filter((w) => many.has(w)).length / few.size >= SAME;
}

/** The questions that stand in at least two of the coach's messages, each as it was put last. */
export function worn(messages) {
  const asked = messages.map((text) => statements(text).filter(isQuestion));
  const often = asked.flat().filter((q) => asked.filter((list) => list.some((other) => sameQuestion(q, other))).length >= TIMES);
  return often.filter((q, i) => !often.slice(i + 1).some((later) => sameQuestion(q, later)));
}

/** The answer without a worn question at its end, unless the person asks what is missing. */
export function withoutWorn(text, questions, said) {
  if (!questions.length || WANTED.test(said)) return text;
  let rest = text.trimEnd();
  for (;;) {
    const line = rest.split("\n").at(-1);
    const last = statements(line).at(-1);
    if (/^\s*([-*+•|>]|\d+[.)、])\s/.test(line) || !last || !isQuestion(last) || !questions.some((q) => sameQuestion(q, last))) break;
    const shorter = rest.slice(0, rest.lastIndexOf(last)).trimEnd();
    if (!shorter) break; // the question is the whole answer
    rest = shorter;
  }
  return rest;
}
