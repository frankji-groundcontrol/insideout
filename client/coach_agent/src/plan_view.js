// A project's plan as text for the agent, with short names for its tasks:
// #a1b2 is the start of a task's id, as long as it takes to tell them apart.
const STATUS = { locked: "locked", pending: "not started", in_progress: "in progress", done: "done", validated: "done and confirmed" };
const FINISHED = ["done", "validated"];

export const day = (when) => when?.slice(0, 10) ?? "";
const plain = (id) => id.replaceAll("-", "");
const title = (n) => n.title.replace(/\s+/g, " ").trim();
const finished = (n) => FINISHED.includes(n.status);

export function createPlanView(nodes) {
  const byId = new Map(nodes.map((n) => [n.id, n]));
  let length = 4;
  while (length < 32 && new Set(nodes.map((n) => plain(n.id).slice(0, length))).size < nodes.length) length++;
  const name = (id) => `#${plain(id).slice(0, length)}`;
  const children = (id) => nodes.filter((n) => (byId.has(n.parentId) ? n.parentId : null) === id).sort((a, b) => a.position - b.position);

  /** The task meant by "#a1b2", "a1b2" or a whole id; undefined when none or more than one is. */
  function find(text) {
    const start = plain(String(text ?? "").trim().replace(/^#/, "").toLowerCase());
    if (start.length < 4 || !/^[0-9a-f]+$/.test(start)) return undefined;
    const found = nodes.filter((n) => plain(n.id).startsWith(start));
    return found.length === 1 ? found[0] : undefined;
  }

  function line(n) {
    const left = finished(n) ? null : n.daysLeft;
    const waits = (n.dependsOn ?? []).filter((id) => byId.has(id)).map(name).join(", ");
    return [
      `${name(n.id)} ${title(n)}`,
      STATUS[n.status] ?? n.status,
      n.ownerName && `in charge: ${n.ownerName}`,
      n.deadline && `due ${day(n.deadline)}${left == null ? "" : left < 0 ? `, ${-left} days late` : `, ${left} days left`}`,
      waits && `waits on ${waits}`,
      n.restrictedWaits?.length && `waits on ${n.restrictedWaits.length} task(s) this person may not open`,
      n.prd && `PRD: ${n.prd.section}${n.prd.changed ? " (its text changed since)" : ""}`,
      !n.acceptance && !finished(n) && !children(n.id).length && 'no "done when"',
      n.access === "view" && "this person can only view it",
    ].filter(Boolean).join("; ");
  }

  const tree = (id, depth) => children(id).flatMap((n) => [`${"  ".repeat(depth)}- ${line(n)}`, ...tree(n.id, depth + 1)]);

  function above(n) {
    const up = [];
    for (let at = byId.get(n.parentId); at; at = byId.get(at.parentId)) up.unshift(title(at));
    return up.join(" > ") || "nothing: it is at the top of the plan";
  }

  return {
    byId, name, find, children, title, finished,
    /** The whole plan, or one task and what is below it. */
    outline: (id = null) => (id ? [`- ${line(byId.get(id))}`, ...tree(id, 1)] : tree(null, 0)).join("\n") || "(no tasks yet)",
    details: (n) => `${line(n)}\nunder: ${above(n)}\nwhat it is: ${n.description || "(nothing written)"}\ndone when: ${n.acceptance || "(not said)"}\n${n.completionReason ? `finished: ${n.completionReason}\n` : ""}`,
    /** The coach's task names as links the page can open, always under the task's own name: a translated one cannot be found. A made-up one leaves only its words. */
    linked(text, projectId) {
      const link = (words, id) => (find(id) ? `[${title(find(id))}](/projects/${projectId}/roadmap/${find(id).id})` : words);
      return text
        .replace(/\[([^\]\n]+)\]\(\s*#([0-9a-f-]{4,36})\s*\)/gi, (_, words, id) => link(words, id))
        .replace(/(^|[^\w/&(#])#([0-9a-f]{4,32})\b/gim, (all, before, id) => (find(id) ? before + link(title(find(id)), id) : all));
    },
  };
}
