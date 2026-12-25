// Checks a draft in code, so that they hold whatever the model thinks of its text.

const GAP = /ASSUMPTION|OPEN QUESTION|假设|待确认|待定/i;
/** Also what the coach proposes itself: nobody should take it for the person's word. */
const MARK = new RegExp(`${GAP.source}|\\bPROPOSED\\b|建议[:：]`, "i");
const EVERYONE = /\b(everyone|everybody|anyone|anybody|all (users|people|kinds of people))\b|所有人|每个人|任何人|所有用户/i;
const VAGUE = /\b(fast|quick(ly)?|eas(y|ily)|simple|simply|intuitive(ly)?|seamless(ly)?|user[- ]friendly|robust|efficient(ly)?|smooth(ly)?)\b|快速|简单|易用|方便|友好|流畅|高效|直观|便捷/gi;
const MEASURE = /\d|[一二两三四五六七八九十百千万半]+\s*[个次天周月年分小秒成倍人份条页%％]|\b(one|two|three|four|five|six|seven|eight|nine|ten|half|twice|every|none|no longer|zero|never)\b|每[个次天周月年一]|不再/i;

const WORDS = Object.fromEntries("zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split(" ").map((w, i) => [w, i]));
Object.assign(WORDS, { twenty: 20, thirty: 30, forty: 40, fifty: 50, sixty: 60, seventy: 70, eighty: 80, ninety: 90, half: 50, twice: 2, dozen: 12, hundred: 100, thousand: 1000 });
const HAN = { 零: 0, 一: 1, 二: 2, 两: 2, 三: 3, 四: 4, 五: 5, 六: 6, 七: 7, 八: 8, 九: 9 };
const UNIT = { 十: 10, 百: 100, 千: 1000, 万: 10000 };

function han(word) {
  let total = 0, digit = 0;
  for (const c of word) {
    if (c in HAN) digit = HAN[c];
    else if (c === "万") [total, digit] = [(total + digit || 1) * UNIT[c], 0];
    else [total, digit] = [total + (digit || 1) * UNIT[c], 0];
  }
  return total + digit;
}

/** Every number the text names, in digits or words. */
function numbersIn(text) {
  const found = new Set();
  for (const [n] of text.matchAll(/\d+(?:[.,]\d+)*/g)) {
    found.add(value(n));
    for (const part of n.split(/[.,]/)) found.add(Number(part)); // 14.30, 1.2.3
  }
  const words = text.toLowerCase().match(/[a-z]+/g) ?? [];
  words.forEach((w, i) => {
    if (!Object.hasOwn(WORDS, w)) return;
    const n = WORDS[w], next = WORDS[words[i + 1]];
    found.add(n);
    if (n >= 20 && n < 100 && next < 10) found.add(n + next); // twenty-five
    if (next >= 100) found.add(n * next); // two hundred
  });
  for (const [w] of text.matchAll(/[零一二两三四五六七八九十百千万]+/g)) found.add(han(w));
  for (const [, n, unit] of text.matchAll(/(\d+(?:\.\d+)?)\s*([万千百k])/gi)) found.add(Number(n) * (UNIT[unit] ?? 1000));
  return found;
}

/** "1,200.5" and "1200.5" are the same number. */
const value = (n) => Number(/^\d{1,3}(,\d{3})+(\.\d+)?$/.test(n) ? n.replaceAll(",", "") : n.replace(",", "."));

/** Numbers of the draft that stand in none of `sources`; those that only count its lines are fine. */
export function strangeNumbers(markdown, sources) {
  const known = numbersIn(sources.join("\n"));
  const strange = [];
  for (const line of unmarked(markdown)) {
    const text = line.replace(/^\s*(#+\s*)?(\*\*)?[A-Za-z]{0,3}\d+[.):、：]\s*/, "").replace(/[A-Za-z][\w-]*\d[\w-]*/g, "");
    for (const [n] of text.matchAll(/\d+(?:[.,]\d+)*/g)) if (value(n) > 1 && !known.has(value(n))) strange.push(n);
  }
  return [...new Set(strange)];
}

/** The lines that claim something: not marked, nor under a heading or lead-in that is. */
export function unmarked(markdown, mark = MARK) {
  let fenced = false, open = false;
  return markdown.split("\n").filter((line) => {
    if (/^\s*```/.test(line)) return void (fenced = !fenced);
    if (/^\s*(#|\*\*[^*]+\*\*:?\s*$)/.test(line) || /[:：]\s*$/.test(line)) open = mark.test(line);
    else if (!line.trim()) return false;
    return !open && !mark.test(line);
  });
}

/** How many lines are marked as a guess or an open question. */
export const markedLines = (markdown) => markdown.split("\n").filter((l) => l.trim()).length - unmarked(markdown, GAP).length;

/**
 * What is wrong with the draft of one section. `must` has to be mended or
 * marked; `should` is said once. Each entry says what to do. A number may come
 * from a picture, which code cannot read.
 */
export function checkDraft(section, markdown, sources, { pictures = false } = {}) {
  const must = [], should = [];
  const lines = unmarked(markdown);
  const strange = strangeNumbers(markdown, sources);
  if (strange.length) (pictures ? should : must).push(`The person never gave these numbers: ${strange.join(", ")}. Remove them, or mark the line [ASSUMPTION].`);
  if (section === "users" && lines.some((l) => EVERYONE.test(l) && !/\b(not|never|no)\b|不是|并非|不面向/i.test(l))) {
    must.push('"Everyone" is no user group. Name the one group that needs it first, or mark it OPEN QUESTION:.');
  }
  if (section === "goals" && !GAP.test(markdown) && !lines.some((l) => MEASURE.test(l))) {
    must.push("No goal can be measured. Add the measure the person gave, or a line that begins OPEN QUESTION: and says what to find out.");
  }
  if (["goals", "requirements", "constraints"].includes(section)) {
    const vague = lines.filter((l) => !MEASURE.test(l)).flatMap((l) => l.match(VAGUE) ?? []);
    if (vague.length) should.push(`Nobody can check these words: ${[...new Set(vague.map((w) => w.toLowerCase()))].join(", ")}. Say what one would see or measure instead.`);
  }
  return { must, should };
}
