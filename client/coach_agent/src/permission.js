// A section changes only when the person's newest message asks for it. Code
// refuses the rest: the coach once rewrote a story after a plain question.
import { plain } from "./reviewer.js";

/** The sections as the page names them (client/lib/l10n, prd.sections.*). */
const TITLES = {
  "en-US": {
    background: "Background & Problem Statement", users: "Target Users & Personas", goals: "Goals & Success Metrics", nonGoals: "Non-Goals",
    stories: "User Stories & Scenarios", requirements: "Functional Requirements", constraints: "Constraints & Dependencies", risks: "Risks & Open Questions",
  },
  "zh-CN": {
    background: "背景与问题陈述", users: "目标用户与画像", goals: "目标与成功指标", nonGoals: "非目标",
    stories: "用户故事与场景", requirements: "功能需求", constraints: "约束与依赖", risks: "风险与待决问题",
  },
};
export const titlesFor = (locale) => TITLES[locale] ?? TITLES["en-US"];

/** Words of someone who wants something written. Too many hits only cost a look by the model. */
const WRITING = /\b(re)?(writ|draft)|\bre(word|phras)|\b(fill|add|chang|edit|updat|replac|put|insert|includ|remov|delet|drop|cut|shorte|expand|extend|improv|fix|correct|revis|polish|translat|mov|merg|mark|mak|complet|finish|creat|simplif|split|please)|\bgo\b|\bdo (it|that|this|them|so)\b|\b(can|could|would|will) you\b|写|改|补|加|删|填|更新|起草|整理|润色|换|修|去掉|缩短|扩|翻译|合并|完善|优化|弄|请(?!问)|帮/i;
const QUESTION = /[?？]|[吗呢][\s。！.!]*$/m;

/** A plain question: it asks for no change, whatever a model makes of it. */
export const onlyAsks = (text) => QUESTION.test(text) && !WRITING.test(text);

/**
 * Which of `sections` the newest message lets the coach change. A second agent
 * looks for the words that ask for each; they count only when they stand in
 * that message. One that holds text has to be meant by itself.
 */
export async function permitted({ sections, prd, said, before, titles, prove }) {
  const lines = sections.map((section) => ({
    section,
    line: prd.sections[section]?.trim() ? `The author asks to change the text that stands in "${titles[section]}".` : `The author asks to write "${titles[section]}", which is empty.`,
  }));
  const found = await prove({ view: "ask", lines, material: `COACH: ${before.slice(-3_000)}\nAUTHOR: ${said}` });
  return found.filter((l) => !l.why && plain(l.quote) && plain(said).includes(plain(l.quote))).map((l) => l.section);
}
