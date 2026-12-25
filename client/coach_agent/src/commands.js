import { defineCommand } from "just-bash/browser";
import { saidIn } from "./context.js";

export const SECTIONS = ["background", "users", "goals", "nonGoals", "stories", "requirements", "constraints", "risks"];

const USAGE = `insideout prd [SECTION]        show the open PRD, or one section
insideout draft SECTION < FILE  replace one section of the open PRD
insideout find [WORD...]        list other PRDs in this workspace holding any of the words, or the newest
insideout read ID               show another PRD; the user is told which
insideout note < FILE           note what the person said about the open PRD
insideout field [NAME...]       say which fields the product belongs to; shows what these must settle
insideout review                have a colleague read the finished PRD with fresh eyes
insideout chat [ID]             show this chat so far, or an earlier one
insideout chats                 list the other chats about the open PRD
sections: ${SECTIONS.join(" ")}
`;

const isId = (id) => /^[0-9a-f-]{36}$/i.test(id ?? "");

// What the page shows while a command runs.
const ACTIVITY = { prd: "prd", find: "find", read: "read", draft: "write", chat: "chat", chats: "chat", note: "think", field: "think", review: "review" };

// The shell pipes bytes, one per character: undecoded, Chinese text would be garbled.
const decode = (stdin) => new TextDecoder().decode(Uint8Array.from(stdin, (c) => c.charCodeAt(0)));

const show = (prd) =>
  `# ${prd.title}\nstatus: ${prd.status}, updated: ${prd.updatedAt}\n` +
  SECTIONS.map((s) => `\n## ${s}\n${prd.sections[s] || "(empty)"}\n`).join("");

/**
 * The one command that leaves the sandbox. Everything the agent can do to the
 * person's work is listed here, and the server checks each call again.
 * `onRead` gets every text of another PRD it hands over.
 */
export function insideoutCommand({ api, prdId, conversationId, emit, onRead, harness, review }) {
  const conversation = `/conversations/${conversationId}`;
  let fetched = {}; // the open PRD's sections as the shell last got them
  const seen = {}; // and as the model last saw them: only that may be replaced

  const actions = {
    async prd([section]) {
      const prd = await api("GET", `/prds/${prdId}`);
      if (section && !SECTIONS.includes(section)) throw new Error(`no section "${section}"\n${USAGE}`);
      fetched = prd.sections;
      return section ? `${prd.sections[section] ?? ""}\n` : show(prd);
    },
    async draft([section], stdin) {
      if (!SECTIONS.includes(section)) throw new Error(`no section "${section ?? ""}"\n${USAGE}`);
      const markdown = stdin.trim();
      if (!markdown) throw new Error(`nothing to write: insideout draft ${section} < FILE`);
      const remark = harness.admit(section, markdown, await api("GET", `/prds/${prdId}`));
      try {
        // An unseen section counts as empty, so the server refuses if it is not.
        const prd = await api("POST", `${conversation}/draft`, { section, markdown, was: seen[section] ?? "" });
        seen[section] = prd.sections[section];
      } catch (e) {
        if (e.status !== 409) throw e;
        delete seen[section];
        throw new Error(`${section} holds text you have not seen. Run "insideout prd ${section}" by itself, read it, then draft again.`);
      }
      emit({ type: "drafted", section });
      return `wrote ${section}\n${remark}`;
    },
    note: (_args, stdin) => harness.note(stdin),
    field: (names) => harness.choose(names),
    async review() {
      if (!harness.coaching.reviewed) throw new Error("the first review starts by itself once every section is written");
      const findings = await review();
      return findings.map((f) => `- ${f.section} (${f.severity}): ${f.issue} ${f.suggestion}\n`).join("") || "nothing to mend\n";
    },
    async find(words) {
      const query = words.map((w) => `q=${encodeURIComponent(w)}`).join("&");
      const found = await api("GET", `${conversation}/prds?${query}`);
      if (!found.length) return "no other PRD matches\n";
      return found.map((p) => `${p.id}  ${p.title}  (${p.status}, ${p.author}, ${p.updatedAt.slice(0, 10)})\n`).join("");
    },
    async read([id]) {
      if (!isId(id)) throw new Error("usage: insideout read ID, with an ID from insideout find");
      const prd = await api("POST", `${conversation}/prds/${id}/read`);
      emit({ type: "source", id: prd.id, title: prd.title });
      onRead(Object.values(prd.sections));
      return show(prd);
    },
    async chats() {
      const others = (await api("GET", `/prds/${prdId}/conversations`)).filter((c) => c.id !== conversationId);
      return others.map((c) => `${c.id}  ${c.title || "(empty)"}  (${c.lastMessageAt.slice(0, 10)})\n`).join("") || "no other chats\n";
    },
    async chat([id = conversationId]) {
      if (id !== conversationId && !isId(id)) throw new Error("usage: insideout chat [ID], with an ID from insideout chats");
      const messages = await api("GET", `/conversations/${id}/messages`);
      return messages.map((m) => `${m.role === "user" ? "User" : "Coach"}: ${saidIn(m)}\n`).join("\n") || "nothing yet\n";
    },
  };

  /** Called with what a finished tool call shows the model. */
  function shown(output) {
    for (const [section, text] of Object.entries(fetched)) if (text && output.includes(text)) seen[section] = text;
  }

  const command = defineCommand("insideout", async ([name, ...args], ctx) => {
    if (!Object.hasOwn(actions, name ?? "")) return { stdout: "", stderr: USAGE, exitCode: name ? 2 : 0 };
    const section = name === "draft" && SECTIONS.includes(args[0]) ? args[0] : undefined;
    emit({ type: "activity", what: ACTIVITY[name], section });
    try {
      return { stdout: await actions[name](args, decode(ctx.stdin)), stderr: "", exitCode: 0 };
    } catch (e) {
      return { stdout: "", stderr: `insideout: ${e.message}\n`, exitCode: 1 };
    } finally {
      emit({ type: "activity", what: null });
    }
  });
  return { command, shown };
}
