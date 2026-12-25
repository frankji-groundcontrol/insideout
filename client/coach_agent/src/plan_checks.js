// The rules a list of suggested changes has to pass before the server sees it.
import { day } from "./plan_view.js";
import { plain } from "./reviewer.js";

/** The day where the person sits, as 2027-01-04. */
export const localDay = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;

function person(people, text) {
  const who = String(text).trim().replace(/^@/, "").toLowerCase();
  const fits = (test) => people.filter((p) => [p.username, p.email, p.userId].some((v) => v && test(v.toLowerCase())));
  const found = [fits((v) => v === who), fits((v) => v.startsWith(who))].find((f) => f.length);
  if (who && found?.length === 1) return found[0].userId;
  throw new Error(`"${text}" is ${found ? "more than one person" : "nobody"} here. People: ${people.map((p) => p.username).join(", ")}`);
}

/**
 * Takes the changes of one list in order and gives each back with whole ids, or
 * throws with how to mend it. `seen` is when each task had last changed as the
 * coach read it: one that changed since is not touched blindly.
 */
export function resolver({ view, people, seen }) {
  const refs = new Set();
  return (change) => {
    const c = structuredClone(change);
    for (const key of ["taskId", "parentId", "onId"]) {
      if (!c[key] || refs.has(c[key])) continue;
      const n = view.find(c[key]);
      if (!n) throw new Error(`${key} "${c[key]}" is no task of this plan, nor the ref of one added before it`);
      if (key === "taskId" && seen.get(n.id) !== n.updatedAt) throw new Error(`${view.name(n.id)} has changed since you read it, or you never did: read it with insideout task ${view.name(n.id)} first`);
      c[key] = n.id;
    }
    if (c.source?.taskId && view.find(c.source.taskId)) c.source.taskId = view.find(c.source.taskId).id;
    if (c.ownerId) c.ownerId = person(people, c.ownerId);
    if (c.ref) refs.add(c.ref);
    return c;
  };
}

/** What is wrong with resolved changes. `once` is worth saying a single time. */
export function faults(changes, view, today) {
  const must = [], once = [];
  const split = new Set(changes.filter((c) => c.action === "add").map((c) => c.parentId));
  const titles = new Set([...view.byId.values()].filter((n) => !view.finished(n)).map((n) => plain(n.title)));
  changes.forEach((c, i) => {
    const at = `change ${i + 1}`;
    if (c.deadline && c.deadline < today) must.push(`${at}: ${c.deadline} has passed; today is ${today}`);
    if (c.action !== "add") return;
    const title = plain(c.title ?? "");
    if (titles.has(title)) must.push(`${at}: there is an unfinished task "${c.title}" already; change that one, or give this one a name of its own`);
    titles.add(title);
    if (!c.acceptance?.trim() && !(c.ref && split.has(c.ref))) once.push(`${at}: say in "acceptance" how anyone can see that "${c.title}" is done`);
    const up = view.byId.get(c.parentId);
    if (c.deadline && up?.deadline && c.deadline > day(up.deadline)) once.push(`${at}: "${c.title}" is due after the task it belongs under (${day(up.deadline)})`);
  });
  return { must, once };
}
