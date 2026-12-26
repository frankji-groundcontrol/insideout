import { SECTIONS } from "./commands.js";
import { insideout, sharedActions } from "./shared_commands.js";

const USAGE = `insideout plan [#TASK]          show the whole plan, or one task and what is below it
insideout task #TASK            show one task in full
insideout check                 show what is late, held up, undated, in nobody's charge or behind the PRD
insideout people                list who can be put in charge
insideout prd [SECTION]         show the PRD this project was made from
insideout propose < FILE        hand the person a list of changes to accept
insideout changes               show what became of your earlier lists
insideout find [WORD...]        list PRDs in this workspace holding any of the words, or the newest
insideout read ID               show another PRD; the user is told which
insideout search WORD...        search the web
insideout open URL              read a web page that a search found or the person gave
insideout chat [ID]             show this chat so far, or an earlier one
insideout chats                 list the other chats about this project
`;

// What the page shows while a command runs.
const ACTIVITY = { plan: "plan", task: "plan", people: "plan", changes: "plan", check: "look", prd: "prd", propose: "propose", find: "find", read: "read", chat: "chat", chats: "chat", search: "web", open: "web" };

const show = (prd) => `# ${prd.title}\nstatus: ${prd.status}\n${SECTIONS.map((s) => `\n## ${s}\n${prd.sections[s] || "(empty)"}\n`).join("")}`;

/**
 * The project manager's way out of the sandbox. It never writes to the plan: it
 * hands in a list, and a person accepts it. The server checks each call again.
 */
export function planCommand({ api, projectId, conversationId, emit, onRead, harness }) {
  const task = (name) => {
    const n = harness.view.find(name);
    if (!n) throw new Error(`no task "${name ?? ""}"; copy its name with # from insideout plan`);
    return n;
  };
  const actions = {
    async plan([name]) {
      await harness.refresh();
      const { view } = harness;
      const root = name && task(name);
      const below = (n) => [n, ...view.children(n.id).flatMap(below)];
      harness.saw(root ? below(root) : [...view.byId.values()]);
      return `${view.outline(root?.id)}\n`;
    },
    async task([name]) {
      await harness.refresh();
      const n = task(name);
      harness.saw([n]);
      return harness.view.details(n);
    },
    async check() {
      await harness.refresh();
      return `${harness.findings()}\n`;
    },
    people: async () => harness.people.map((p) => `${p.username} (${p.role})\n`).join(""),
    async prd([section]) {
      const { prd } = harness;
      if (!prd) throw new Error("there is no PRD here that this person can open");
      if (section && !SECTIONS.includes(section)) throw new Error(`no section "${section}"; there are ${SECTIONS.join(" ")}`);
      return section ? `${prd.sections[section] || "(empty)"}\n` : show(prd);
    },
    async propose(_args, stdin) {
      const count = await harness.propose(stdin);
      emit({ type: "proposed", count });
      return `handed in ${count} change(s). Nothing has changed yet: the person sees the list under this chat and ticks what they accept.\n`;
    },
    async changes() {
      await harness.refresh();
      return `${harness.decisions(20)}\n`;
    },
    ...sharedActions({ api, conversationId, chatsOf: `/projects/${projectId}`, emit, onRead, harness, show }),
  };
  return { command: insideout({ actions, usage: USAGE, activity: ACTIVITY, emit }), shown() {}, flush: async () => "" };
}
