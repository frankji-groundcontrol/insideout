import { linksIn, pageOf } from "./checks.js";
import { faults, localDay, resolver } from "./plan_checks.js";
import { createPlanView, day } from "./plan_view.js";
import { honest } from "./reply.js";

const MAX_PAGE = 30_000; // characters of a page that a claim is checked against
const MAX_LISTS = 40_000; // and of the lists suggested before
const KINDS = {
  late: "late", blocked: "held up by a task that is late, due after it, or not finished", prd_changed: "linked to PRD text that changed since",
  undated: "without a date", no_owner: "with nobody in charge",
};
const REFUSALS = {
  change_source: "its source could not be found: quote words that stand exactly like that in the PRD section, or in what the person wrote",
  change_nothing: "it would change nothing: the task is like that already",
  forbidden: "this person may not make that change themselves; say who can",
  not_found: "no such task",
};

/**
 * What stands between the coach and a poor plan: the plan as it is now, what the
 * server's check finds in it, what became of earlier suggestions, and the rules
 * a list of changes has to pass. The rules hold in code; the coach only reads
 * the reasons.
 */
export function createPlanHarness({ api, projectId, rootId, mine, conversationId, prove }) {
  let view = createPlanView([]);
  let project, people = [], check = { findings: [] }, lists = [], prd = null;
  const said = [], talk = [];
  const read = []; // texts of other PRDs handed over
  const pages = new Map(); // what was found and read on the web, by address
  const seen = new Map(); // when each task had last changed as the coach read it
  const warned = new Set();

  async function load() {
    project = await api("GET", `/projects/${projectId}`);
    const [, messages, members] = await Promise.all([
      refresh(), api("GET", `/conversations/${conversationId}/messages`), api("GET", `/workspaces/${project.workspaceId}/members`),
    ]);
    people = members;
    messages.forEach((m, i) => m.role === "user" && hear(m.content, m.images, messages.slice(0, i).findLast((b) => b.role !== "user" && b.content)?.content));
  }

  async function refresh() {
    const [nodes, found, changes, text] = await Promise.all([
      // Dependencies can cross branches, so only the check follows the open task.
      api("GET", `/projects/${projectId}/roadmap`),
      api("GET", `/projects/${projectId}/check${rootId ? `?root=${encodeURIComponent(rootId)}` : ""}`),
      api("GET", `/projects/${projectId}/changes`),
      project.prdId ? api("GET", `/prds/${project.prdId}`).catch(() => null) : null, // they may see the plan and not the PRD
    ]);
    [view, check, lists, prd] = [createPlanView(nodes), found, changes, text];
  }

  /** `before` is what the coach had said last. */
  function hear(text, _images, before = "") {
    said.push(text);
    talk.push(`COACH: ${before.slice(-3_000)}\nPERSON: ${text}`);
  }

  /** Those not said yet, whatever place in the list they are about. */
  function unwarned(list) {
    const key = (s) => s.replace(/^change \d+/, "");
    const fresh = list.filter((s) => !warned.has(key(s)));
    fresh.forEach((s) => warned.add(key(s)));
    return fresh;
  }

  /** Hands a list of changes to the person once it passes. Resolves to how many there are. */
  async function propose(text, now = new Date()) {
    let list;
    try {
      list = JSON.parse(text.trim().replace(/^```\w*\n|\n```$/g, ""));
    } catch (e) {
      throw new Error(`that is no JSON (${e.message})`);
    }
    if (!Array.isArray(list?.changes) || !list.changes.length || !list.summary?.trim?.()) throw new Error('write {"summary": "what the list is for", "changes": [...]}');
    await refresh();
    const resolve = resolver({ view, people, seen });
    const changes = [], problems = [];
    list.changes.forEach((c, i) => {
      try {
        changes.push(resolve(c));
      } catch (e) {
        problems.push(`change ${i + 1}: ${e.message}`);
      }
    });
    if (!problems.length) {
      const { must, once } = faults(changes, view, localDay(now));
      problems.push(...must, ...unwarned(once));
    }
    if (!problems.length) problems.push(...(await invented(list.summary, changes)));
    if (!problems.length) {
      try {
        await api("POST", `/projects/${projectId}/changes`, { summary: list.summary, changes, conversationId });
      } catch (e) {
        if (!e.problems) throw e;
        problems.push(...e.problems.map((p) => `change ${p.change + 1}: ${REFUSALS[p.code] ?? p.error}`));
      }
    }
    if (problems.length) throw new Error(`nothing was handed in:\n${problems.join("\n")}`);
    await refresh();
    return changes.length;
  }

  /** The person decides on the reasons, so nothing in them may be made up. Said once: the check may be wrong, and they see the source. */
  async function invented(summary, changes) {
    const lines = [summary, ...changes.map((c) => c.reason ?? "")].map((line) => ({ line }));
    const bad = (await prove({ view: "plan", lines, material: material(summary) })).filter((l) => l.why);
    return unwarned(bad.map((l) => `the reason "${l.line}": nobody said ${l.why}. Give a reason that you know`));
  }

  /** Everything a statement may rest on. */
  function material(text) {
    const cited = [...new Set(linksIn(text).map(pageOf))].filter((l) => pages.has(l));
    return ["# The person's talk with the coach", ...talk, "# Where the plan stands, kept by the app", status(), "# What became of the suggestions", decisions(20), "# The plan", view.outline(),
      "# The tasks the coach read, in full, as they are now", ...[...seen.keys()].flatMap((id) => (view.byId.has(id) ? view.details(view.byId.get(id)) : [])),
      "# The changes the coach suggested to the person, newest list first. They would replace what the tasks say now", lists.slice(0, 10).map(inFull).join("\n").slice(0, MAX_LISTS),
      `# People\n${people.map((p) => p.username).join(", ")}`,
      ...(prd ? [`# The PRD: ${prd.title}`, ...Object.entries(prd.sections).map(([k, v]) => `## ${k}\n${v || "(empty)"}`)] : []),
      ...read.map((t) => `# Shown to the person\n${t}`), ...cited.map((l) => `# Web page ${l}\n${pages.get(l).slice(0, MAX_PAGE)}`)].join("\n");
  }

  /** The coach's answer: what nobody can back is marked, and each task it names is a link. */
  async function reply(text, done) {
    const known = new Set([...pages.keys(), ...said.flatMap(linksIn).map(pageOf)]);
    const facts = [material(text), "# What the coach did for this answer", ...(done.length ? done : ["nothing"])].join("\n");
    const checked = await honest(text, async (sentences) => {
      const first = await prove({ view: "plan", lines: sentences.map((line) => ({ line })), material: facts });
      const doubted = first.filter((l) => l.why);
      if (!doubted.length) return first;
      // The first look is quick and doubts too much: only what a careful one doubts as well is marked.
      return prove({ view: "plan", effort: "low", lines: doubted.map(({ line }) => ({ line })), material: facts }).catch(() => first);
    }, known);
    return view.linked(checked, projectId);
  }

  /** Findings for the open task and its descendants, or the whole project. */
  function findings() {
    const holder = (w) => (w.restricted ? `a task they may not open${w.ownerName ? ` (ask ${w.ownerName})` : ""}` : `${view.name(w.id)} ${w.title}`);
    const line = (f) => [`- ${view.name(f.id)} ${f.title}`, f.deadline && `due ${day(f.deadline)}`, f.inCharge && `in charge: ${f.inCharge}`,
      f.waitsOn?.length && `held up by ${f.waitsOn.map(holder).join(" and ")}`, f.section && `section ${f.section}`].filter(Boolean).join(", ");
    return Object.entries(KINDS).flatMap(([kind, what]) => {
      const mine = check.findings.filter((f) => f.kind === kind);
      return mine.length ? [`${mine.length} ${what}:`, ...mine.map(line)] : [];
    }).join("\n") || "nothing";
  }

  /** What became of the coach's lists, newest first. */
  function decisions(max = 5) {
    const what = (c) => `${c.action} ${c.title ?? (view.byId.has(c.taskId) ? view.title(view.byId.get(c.taskId)) : "a task")}`;
    const how = (l) => {
      const no = l.changes.filter((c) => c.accepted === false).map(what).join("; ");
      return { open: "not decided yet", rejected: "turned down", undone: "accepted, then taken back", accepted: no ? `accepted, except: ${no}` : "accepted" }[l.state];
    };
    return lists.slice(0, max).map((l) => `- "${l.summary || "(no summary)"}", ${l.changes.length} change(s): ${how(l)}`).join("\n") || "none yet";
  }

  /** A list with all it says, for the check of an answer that tells about it. */
  function inFull(l) {
    const word = (k, v) => (typeof v !== "string" ? "" : k === "ownerId" ? people.find((p) => p.userId === v)?.username ?? "" : view.byId.has(v) ? view.title(view.byId.get(v)) : v);
    const told = (c) => Object.entries(c).filter(([k, v]) => k !== "ref" && word(k, v)).map(([k, v]) => `${k}: ${word(k, v)}`).join("; ");
    return [`"${l.summary}", ${l.state}:`, ...l.changes.map((c) => `- ${told(c)}`)].join("\n");
  }

  /** Where the plan stands: the model reads it before every reply. */
  function status(now = new Date()) {
    const open = rootId && view.byId.get(rootId);
    const tasks = [...view.byId.values()];
    const below = (id) => tasks.filter((n) => n.parentId === id).reduce((sum, n) => sum + 1 + below(n.id), 0);
    const own = mine?.filter((id) => view.byId.has(id)).map((id) => `${view.name(id)} ${view.title(view.byId.get(id))} (sub-tasks: ${below(id)})`);
    return [
      `Today is ${now.toLocaleDateString("en-GB", { weekday: "long" })}, ${localDay(now)}.`,
      `Project: ${project.title}. This person can ${project.access} it.${project.access === "view" ? ` They can change only: ${tasks.filter((n) => n.canWrite).map((n) => `${view.name(n.id)} ${view.title(n)}`).join(", ") || "nothing"}. Suggest no change to the rest.` : ""}`,
      open ? `Open on their screen: ${view.name(open.id)} ${view.title(open)} and what is below it. "This" means that task.` : own ? `Open on their screen: their own work. "My tasks" means exactly these and their sub-tasks: ${own.join(", ") || "none"}. A task that waits on one of them is not its sub-task.` : "Open on their screen: the whole plan.",
      `In the project, ${tasks.length} tasks, ${tasks.filter(view.finished).length} finished.`,
      `The app's check finds in ${open ? `${view.name(open.id)} ${view.title(open)} and its sub-tasks` : "the whole plan"}:\n${findings()}`,
      `Your earlier suggestions:\n${decisions()}`,
      !project.prdId ? "The project was made without a PRD." : prd ? `Its PRD: "${prd.title}", ${prd.status}.` : "It has a PRD that this person may not open.",
    ].join("\n");
  }

  return {
    load, refresh, hear, unhear: () => (talk.pop(), said.pop()), propose, reply, status, findings, decisions,
    /** The model has read these tasks as they are now. */
    saw: (nodes) => nodes.forEach((n) => seen.set(n.id, n.updatedAt)),
    get view() { return view; },
    get people() { return people; },
    get prd() { return prd; },
    sawOther: (texts) => read.push(...texts),
    sawPage: (link, text) => pages.set(pageOf(link), `${pages.get(pageOf(link)) ?? ""}\n${text}`),
    mayOpen: (link) => [...pages.keys(), ...said.flatMap(linksIn).map(pageOf)].includes(pageOf(link)),
    forgotGuide: () => {},
  };
}
