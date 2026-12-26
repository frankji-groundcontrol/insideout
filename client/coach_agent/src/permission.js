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

/** A message that is nothing but a go-ahead: yes, go ahead / 好的，继续写吧. */
const START = /\b(go (ahead|on|for it)|proceed|continue|carry on|do (it|that|so)|write)\b|继续|写|开始|动手/i;
const GO_AHEAD = /^[\s\p{P}]*(?:(?:(?:yes|yep|yeah|sure|ok|okay|fine|good|great|perfect|please|just|now|then|and|it|all|with|that|go|ahead|on|for|proceed|continue|carry|do|so|write)(?![a-z])|好|可以|行|嗯|对|是|的|啊|呀|吧|了|请|你|那|就|继续|接着|直接|现在|开始|动手|写|下去)[\s\p{P}]*)+$/iu;
export const goesAhead = (text) => START.test(text) && !QUESTION.test(text) && GO_AHEAD.test(text);

/** What a plain go-ahead lets the coach write: the empty sections it had named, else all empty ones. */
export function opened(prd, before, titles) {
  const empty = Object.keys(titles).filter((s) => !prd.sections[s]?.trim());
  const named = empty.filter((s) => before.includes(titles[s]));
  return named.length ? named : empty;
}

/** Whether the coach has said that a change takes the PRD from approved back to draft. A PRD may be about approvals, so one word is not enough. */
export const warnsOfDraft = (text) => /\bapprov|批准|审批|审核|评审|已通过/i.test(text) && /\bdraft|草稿/i.test(text);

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
