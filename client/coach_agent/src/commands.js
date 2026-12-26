import { titlesFor } from "./permission.js";
import { insideout, sharedActions } from "./shared_commands.js";

export const SECTIONS = ["background", "users", "goals", "nonGoals", "stories", "requirements", "constraints", "risks"];

const USAGE = `insideout prd [SECTION]        show the open PRD, or one section
insideout draft SECTION < FILE  replace one section of the open PRD
insideout find [WORD...]        list other PRDs in this workspace holding any of the words, or the newest
insideout read ID               show another PRD; the user is told which
insideout note < FILE           note what the person said about the open PRD
insideout field [NAME...]       say which fields the product belongs to; shows what these must settle
insideout guide                 show how to write each section
insideout review                have a colleague read the finished PRD with fresh eyes
insideout search WORD...        search the web
insideout open URL              read a web page that a search found or the person gave
insideout chat [ID]             show this chat so far, or an earlier one
insideout chats                 list the other chats about the open PRD
sections: ${SECTIONS.join(" ")}
`;

// What the page shows while a command runs.
const ACTIVITY = { prd: "prd", find: "find", read: "read", draft: "write", chat: "chat", chats: "chat", note: "think", field: "think", guide: "think", review: "review", search: "web", open: "web" };

const show = (prd) =>
  `# ${prd.title}\nstatus: ${prd.status}, updated: ${prd.updatedAt}\n` +
  SECTIONS.map((s) => `\n## ${s}\n${prd.sections[s] || "(empty)"}\n`).join("");

const lower = (s) => s.toLowerCase();
const NAMES = Object.fromEntries(SECTIONS.map((s) => [s, [s, ...["en-US", "zh-CN"].map((l) => titlesFor(l)[s])].map(lower)]));

/** The section that a line names and nothing else: "## users", "**非目标**". */
function headingOf(line) {
  const name = /^\s*(?:#{1,6}\s+|\*\*)(.+?)[\s*#:：]*$/.exec(line)?.[1];
  return name && SECTIONS.find((s) => NAMES[s].includes(lower(name.trim())));
}

/**
 * The text of each of `sections`, which stand under their names when there are
 * several. The names themselves go: the page shows its own titles.
 */
export function partsOf(sections, markdown) {
  const parts = new Map(sections.map((s) => [s, []]));
  let at = sections.length === 1 ? sections[0] : null;
  for (const line of markdown.split("\n")) {
    const named = headingOf(line);
    if (parts.has(named)) at = named;
    else if (at) parts.get(at).push(line);
    else if (line.trim()) throw new Error(`begin each part with its section, such as "## ${sections[0]}"`);
  }
  const texts = [...parts].map(([section, lines]) => ({ section, markdown: lines.join("\n").trim() }));
  const empty = texts.filter((t) => !t.markdown).map((t) => t.section);
  if (empty.length) throw new Error(`nothing to write for ${empty.join(", ")}: insideout draft SECTION < FILE`);
  return texts;
}

/**
 * The one command that leaves the sandbox. Everything the agent can do to the
 * person's work is listed here, and the server checks each call again.
 * `onRead` gets every text of another PRD it hands over.
 */
export function insideoutCommand({ api, prdId, conversationId, emit, onRead, harness, review }) {
  const conversation = `/conversations/${conversationId}`;
  let fetched = {}; // the open PRD's sections as the shell last got them
  const seen = {}; // and as the model last saw them: only that may be replaced

  let waiting = []; // drafts of this command: checked together, since each check takes seconds

  /** Writes the waiting drafts that pass, and tells how each went. */
  async function flush() {
    if (!waiting.length) return "";
    const drafts = waiting;
    waiting = [];
    emit({ type: "activity", what: "check", section: drafts.length === 1 ? drafts[0].section : undefined });
    try {
      const checked = await harness.proven(drafts, await api("GET", `/prds/${prdId}`));
      const told = [];
      for (const d of checked) told.push(d.refused ?? (await write(d).catch((e) => e.message)));
      return `${told.join("\n")}\n`;
    } catch (e) {
      return `${e.message}\n`;
    } finally {
      emit({ type: "activity", what: null });
    }
  }

  async function write({ section, text, remark, proof }) {
    const was = seen[section] ?? "";
    try {
      // An unseen section counts as empty, so the server refuses if it is not.
      const prd = await api("POST", `${conversation}/draft`, { section, markdown: text, was, proof, ...(harness.mayEndApproval() && { endApproval: true }) });
      seen[section] = prd.sections[section];
    } catch (e) {
      if (e.code === "prd_approved") throw new Error(harness.stillApproved(section)); // approved since it was read
      if (e.status !== 409) throw e;
      delete seen[section];
      throw new Error(`${section} holds text you have not seen. Run "insideout prd ${section}" by itself, read it, then draft again.`);
    }
    emit({ type: "drafted", section, was });
    return `wrote ${section}\n${remark}`.trimEnd();
  }

  const actions = {
    async prd([section]) {
      const prd = await api("GET", `/prds/${prdId}`);
      if (section && !SECTIONS.includes(section)) throw new Error(`no section "${section}"\n${USAGE}`);
      fetched = prd.sections;
      return section ? `${prd.sections[section] ?? ""}\n` : show(prd);
    },
    async draft(sections, stdin) {
      const wrong = sections.length ? sections.filter((s) => !SECTIONS.includes(s)) : [""];
      if (wrong.length) throw new Error(`no section "${wrong[0]}"\n${USAGE}`);
      const parts = partsOf(sections, stdin);
      const prd = await api("GET", `/prds/${prdId}`);
      const problems = [];
      for (const { section, markdown } of parts) {
        try {
          const remark = harness.admit(section, markdown, prd);
          waiting = [...waiting.filter((d) => d.section !== section), { section, markdown, remark }];
        } catch (e) {
          problems.push(e.message);
        }
      }
      if (problems.length) throw new Error(problems.join("\n"));
      return "";
    },
    note: (_args, stdin) => harness.note(stdin),
    field: (names) => harness.choose(names),
    guide: async () => `${harness.guide()}\n`,
    async review() {
      const { sections } = await api("GET", `/prds/${prdId}`);
      const empty = SECTIONS.filter((s) => !sections[s]?.trim());
      if (empty.length) throw new Error(`still empty: ${empty.join(", ")}. Write them first`);
      const findings = await review();
      return findings.map((f) => `- ${f.section} (${f.severity}): ${f.issue} ${f.suggestion}\n`).join("") || "nothing to mend\n";
    },
  };

  Object.assign(actions, sharedActions({ api, conversationId, chatsOf: `/prds/${prdId}`, emit, onRead, harness, show }));

  /** Called with what a finished tool call shows the model. */
  function shown(output) {
    for (const [section, text] of Object.entries(fetched)) if (text && output.includes(text)) seen[section] = text;
  }

  return { command: insideout({ actions, usage: USAGE, activity: ACTIVITY, emit, flush, waits: "draft", sections: SECTIONS }), shown, flush };
}
