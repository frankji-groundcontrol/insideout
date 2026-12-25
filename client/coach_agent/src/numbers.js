// The numbers a text names: in digits, in English words and in Chinese numerals.
const SMALL = Object.fromEntries("zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split(" ").map((w, i) => [w, i]));
Object.assign(SMALL, { twenty: 20, thirty: 30, forty: 40, fifty: 50, sixty: 60, seventy: 70, eighty: 80, ninety: 90 });
const LARGE = { dozen: 12, hundred: 100, thousand: 1000, million: 1e6, billion: 1e9 };
const WORD = [...Object.keys(SMALL), ...Object.keys(LARGE)].join("|");
const PHRASE = new RegExp(`\\b(?:${WORD})(?:(?:\\s+and\\s+|[\\s-]+)(?:${WORD}))*\\b`, "gi");
const HAN = { 零: 0, 一: 1, 二: 2, 两: 2, 三: 3, 四: 4, 五: 5, 六: 6, 七: 7, 八: 8, 九: 9 };
const UNIT = { 十: 10, 百: 100, 千: 1000, 万: 1e4, 亿: 1e8 };
const NUMERAL = "[零一二两三四五六七八九十百千万亿]+";
const TIMES = { ...UNIT, 成: 10, k: 1e3, thousand: 1e3, m: 1e6, million: 1e6, bn: 1e9, billion: 1e9 };

/** 两万五 is 25,000: a last digit without a unit counts tenths of the one before. */
export function han(word) {
  let total = 0, digit = 0, unit = 1;
  for (const c of word) {
    if (c in HAN) [digit, unit] = [HAN[c], c === "零" ? 1 : unit];
    else if (UNIT[c] >= 1e4) [total, digit, unit] = [(total + digit || 1) * UNIT[c], 0, UNIT[c]];
    else [total, digit, unit] = [total + (digit || 1) * UNIT[c], 0, UNIT[c]];
  }
  return total + digit * (unit >= 100 ? unit / 10 : 1);
}

/** What an English phrase such as "a hundred and fifty" may mean: every value on the way. */
function spelled(phrase) {
  const values = [];
  let total = 0, current = 0;
  for (const w of phrase.toLowerCase().match(/[a-z]+/g)) {
    const small = SMALL[w], large = LARGE[w];
    if (small !== undefined) values.push(small), (current += small);
    else if (large >= 1000) [total, current] = [total + (current || 1) * large, 0];
    else if (large) values.push(large), (current = (current || 1) * large);
    values.push(total + current);
  }
  return values;
}

/** "1,200.5" and "1200.5" are the same number. */
export const value = (n) => Number(/^\d{1,3}(,\d{3})+(\.\d+)?$/.test(n) ? n.replaceAll(",", "") : n.replace(",", "."));

/** Every number the text names. Rather one too many: a number missed here is refused to its owner. */
export function numbersIn(text) {
  const found = new Set();
  for (const [n] of text.matchAll(/\d+(?:[.,]\d+)*/g)) {
    found.add(value(n));
    for (const part of n.split(/[.,]/)) found.add(Number(part)); // 14.30, 1.2.3
  }
  for (const [p] of text.matchAll(PHRASE)) spelled(p).forEach((n) => found.add(n));
  for (const [w] of text.matchAll(new RegExp(NUMERAL, "g"))) found.add(han(w));
  for (const [, n] of text.matchAll(new RegExp(`(${NUMERAL})成`, "g"))) found.add(han(n) * 10);
  for (const [, n, unit] of text.matchAll(/(\d+(?:[.,]\d+)*)\s*(thousand|million|billion|bn|[万千百亿成km])/gi)) found.add(value(n) * TIMES[unit.toLowerCase()]);
  for (const [, n] of text.matchAll(/(\d{1,2})(?:[:.]\d\d)?\s*p\.?m\b/gi)) found.add(Number(n) + 12);
  if (/\bhalf\b|半/i.test(text)) found.add(50).add(30); // per cent, minutes
  if (/\btwice\b/i.test(text)) found.add(2);
  return found;
}

// Only words that surely count something: "one", "十分" (very) and "万一" (in case) do not.
const SPELLED = /\b(twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|million|billion|dozen)\b/i;
const COUNTED = new RegExp(`(${NUMERAL})(?=个?(?:天|周|月|年|人|单|次|分钟|小时|元|成))`, "g");

/** The numbers a text states, each as written with the values it may have. */
export function statedNumbers(text) {
  const digits = [...text.matchAll(/\d+(?:[.,]\d+)*/g)].map(([n]) => [n, [value(n)]]);
  const words = [...text.matchAll(PHRASE)].filter(([p]) => SPELLED.test(p)).map(([p]) => [p, spelled(p).slice(-1)]);
  const chinese = [...text.matchAll(COUNTED)].filter(([, n]) => !/^[千万百]{2,}$/.test(n) && (han(n) >= 10 || text.includes(`${n}成`))).map(([, n]) => [n, [han(n), han(n) * 10]]);
  return [...digits, ...words, ...chinese].filter(([, values]) => values[0] > 1);
}
