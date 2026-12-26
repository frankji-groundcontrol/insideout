import { Agent, streamProxy } from "@earendil-works/pi-agent-core";
import { ApiError, apiError } from "./api.js";
import { insideoutCommand, SECTIONS } from "./commands.js";
import { nextNotes } from "./compact.js";
import { fitContext, textOf } from "./context.js";
import { createHarness, withStatus } from "./harness.js";
import { titlesFor } from "./permission.js";
import { planCommand } from "./plan_commands.js";
import { createPlanHarness } from "./plan_harness.js";
import { planPrompt } from "./plan_prompt.js";
import { backing } from "./proof.js";
import { languageOf, systemPrompt } from "./prompt.js";
import { leftOff, unchecked } from "./reply.js";
import { reviewPrd } from "./reviewer.js";
import { saveState } from "./save.js";
import { failWhenSilent } from "./silence.js";
import { createWorkspace } from "./workspace.js";

const MAX_MESSAGE = 10_000; // the server's limit for the current coach
const MAX_OUTPUT = 24_000; // of one command, in characters

// The server chooses the real model; Pi only needs a description to run with.
// The small window is when it makes notes: after about 20,000 new tokens.
const MODEL = {
  id: "server", name: "server", api: "openai-responses", provider: "insideout", baseUrl: "",
  reasoning: false, input: ["text"], cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
  contextWindow: 36_384, maxTokens: 4096,
};

const PROOFS_AT_ONCE = 4;
const PROOF_TIMEOUT = 40_000; // of one check of a draft
const NOTE_TRIES = 3;
const NOTE_TIMEOUT = 120_000; // of one try
const NOTE_WAIT = 90_000; // the longest a reply waits for notes
const BUSY_TRIES = 4; // the server lets each wait for a place, too
const SAVE_DELAYS = [1_000, 3_000, 9_000]; // before trying a save again
const SILENCE = 40_000; // of a reply; the server sends something every 15 seconds
const QUIET = 180_000; // the longest a message may go without a step: pings keep a stuck reply alive

/**
 * The coach for one conversation, about a PRD (`prdId`) or a project's plan
 * (`projectId`, with the task open on screen in `rootId`, or on My Work the person's own tasks in `mine`): restores it, runs the
 * agent and saves every step. `emit` tells the page what happens; `fetchStream` is the transport.
 */
export async function createCoach({
  api, apiBase, getToken, conversationId, prdId, projectId, rootId, mine, locale, emit: tell,
  retryDelay = 2_000, saveDelays = SAVE_DELAYS, silence = SILENCE, quiet = QUIET,
}) {
  const emit = (e) => (progress(), tell(e));
  const stateUrl = `/conversations/${conversationId}/state`;
  const proxyUrl = `${apiBase}/conversations/${conversationId}`;
  const about = { api, prdId, projectId, rootId, mine, conversationId, locale, prove: (what) => prove(what) };
  const harness = projectId ? createPlanHarness(about) : createHarness(about);
  const [state] = await Promise.all([api("GET", stateUrl), harness.load()]);
  const onRead = (texts) => {
    shell.keepOut(texts);
    harness.sawOther(texts);
  };
  let done = []; // what the coach did for the current message, in words
  const wrote = new Set(); // the sections it wrote for it
  const told = (e) => {
    if (e.type === "drafted") wrote.add(e.section), done.push(`The coach wrote or changed the section ${e.section}. ${e.was ? `It said before:\n${e.was}` : "It was empty."}`);
    if (e.type === "source") done.push(`The coach read the PRD "${e.title}".`);
    if (e.type === "proposed") done.push(`The coach handed the person a list of ${e.count} suggested changes. The plan itself has not changed.`);
    if (e.what === "web") done.push("The coach searched or read the web.");
    emit(e);
  };
  const product = (projectId ? planCommand : insideoutCommand)({ ...about, emit: told, onRead, harness, review: () => review() });
  const shell = createWorkspace(state.files, [product.command]);
  let savedCount = state.messages.length;
  let notes = state; // its summary and summarySteps
  let compacting = null; // the promise of the notes being made
  let waited = false; // this message has waited for notes once
  let refusal = null; // why the server refused a model call or a save
  let halt = new AbortController(); // of the current message; Stop aborts it
  let stalled = null; // the error of a message that was given up
  let waiting = null; // the timer that gives it up

  /** A step was made: the message under way gets its time anew. */
  function progress() {
    if (!waiting) return;
    clearTimeout(waiting);
    waiting = setTimeout(giveUp, quiet);
  }
  function giveUp() {
    stalled = new ApiError(null, { error: "the coach stopped responding", code: "upstream_stall" });
    stop();
  }

  const agent = new Agent({
    initialState: {
      systemPrompt: (projectId ? planPrompt : systemPrompt)(locale),
      messages: state.messages,
      model: MODEL,
      tools: [shellTool(shell, product)],
    },
    transformContext: async (messages, signal) => {
      let fit = fitContext(messages, notes);
      if (fit.gap && !waited) { // nothing is left out before its notes were tried
        waited = true;
        await Promise.race([compact(), aborted(signal), aborted(AbortSignal.timeout(NOTE_WAIT))]);
        fit = fitContext(messages, notes);
      }
      return withStatus(fit.messages, harness.status());
    },
    streamFn: async (model, context, options) =>
      streamProxy(model, context, {
        ...options,
        authToken: await getToken().catch((e) => {
          refusal = e;
          throw e;
        }),
        proxyUrl,
      }),
  });

  /** Model calls beside the conversation. */
  const proxied = (path) => async (model, context, options) =>
    streamProxy(model, context, { ...options, authToken: await getToken(), proxyUrl: proxyUrl + path });

  /** What stands behind each line. When this cannot be found out, a draft is not written. */
  async function prove({ lines, material, whole, pictures, view, effort }) {
    const size = Math.max(5, Math.ceil(lines.length / PROOFS_AT_ONCE)); // side by side, since the person waits
    const groups = Array.from({ length: Math.ceil(lines.length / size) }, (_, i) => lines.slice(i * size, (i + 1) * size));
    const look = (group) => {
      const check = () => backing({ view, effort, lines: group, material, whole, pictures, model: MODEL, streamFn: proxied("/check"), signal: AbortSignal.any([halt.signal, AbortSignal.timeout(PROOF_TIMEOUT)]) });
      return check().catch((e) => (halt.signal.aborted ? Promise.reject(e) : check()));
    };
    try {
      return (await Promise.all(groups.map(look))).flat();
    } catch {
      throw new Error("the text could not be checked against what the person said, so it was not written. Try once more, or tell them to ask again in a minute");
    }
  }

  // streamProxy keeps only the text of a refusal; the page needs its code.
  const plainFetch = globalThis.fetch;
  globalThis.fetch = async (url, init) => {
    if (!url.endsWith?.("/api/stream")) return plainFetch(url, init);
    if (url !== `${proxyUrl}/api/stream`) return plainFetch(url, { ...init, credentials: "omit" }); // for the notes
    try {
      let res;
      for (let tries = 1; !(res = await plainFetch(url, { ...init, credentials: "omit" })).ok; tries++) {
        refusal = await apiError(res.clone());
        // Every step of an answer needs a free place at the server: one that is busy must not cut it in half.
        if (refusal.code !== "circuit_open" || tries === BUSY_TRIES || init.signal?.aborted) return res;
        await Promise.race([new Promise((ok) => setTimeout(ok, 4 * retryDelay)), aborted(init.signal)]);
      }
      refusal = null;
      const lost = () => (refusal = new ApiError(0, { error: "the connection to the server was lost" }));
      return new Response(failWhenSilent(res.body, silence, lost), res);
    } catch (e) {
      refusal = init.signal?.aborted ? null : new ApiError(0, { error: "the server could not be reached" });
      throw e;
    }
  };

  const history = () => agent.state.messages.filter((m) => m.role !== "system");

  async function save() {
    const messages = history().slice(savedCount);
    const { files, markSaved } = await shell.changes();
    if (!messages.length && !Object.keys(files).length) return;
    try {
      await saveState(api, stateUrl, { after: savedCount, messages, files }, saveDelays);
    } catch (e) {
      e.reload = e.status === 409; // another tab went on: this copy is out of date
      refusal = e;
      throw e; // ends the run
    }
    savedCount += messages.length;
    markSaved();
  }

  // The text of an answer reaches the page only when it has been checked, so it is not shown as it comes.
  agent.subscribe(async (event) => {
    progress();
    if (event.type !== "message_end" || event.message.role === "user") return;
    const { message } = event;
    if (message.role === "assistant") {
      if (message.stopReason === "error" || message.stopReason === "aborted") {
        agent.state.messages.pop(); // nobody saw it, and it was not checked
        // prompt() decides about the user's message; after a failed save, do not try again.
        if (message.stopReason === "error" || refusal) return;
      }
      const text = textOf(message);
      if (text && message.stopReason !== "aborted") {
        emit({ type: "activity", what: "check" });
        const checked = await harness.reply(text, done).catch(() => unchecked(text));
        emit({ type: "activity", what: null });
        const first = message.content.findIndex((c) => c.type === "text");
        message.content = message.content.flatMap((c, i) => (c.type !== "text" ? [c] : i === first ? [{ ...c, text: checked }] : []));
        emit({ type: "message", text: checked });
      }
    }
    // Before the tool runs: a read is recorded on the reply that asked for it.
    await save();
  });

  /** Finds out before a message is charged that this tab is out of date or the server out of reach. */
  async function check() {
    try {
      await Promise.race([Promise.all([api("POST", stateUrl, { after: savedCount, messages: [], files: {} }), harness.refresh()]), aborted(halt.signal)]);
    } catch (e) {
      throw Object.assign(e, { undone: true, reload: e.status === 409 });
    }
    if (halt.signal.aborted) throw Object.assign(new ApiError(null, { error: "stopped", code: "stopped" }), { undone: true });
  }

  /** Resolves to whether the person stopped it before the answer was whole. */
  async function prompt(text, images = []) {
    if (text.length > MAX_MESSAGE) throw Object.assign(new ApiError(400, { error: "message too long", code: "message_too_long" }), { undone: true });
    const before = agent.state.messages.length;
    const savedBefore = savedCount;
    refusal = stalled = null;
    halt = new AbortController();
    waited = false;
    done = [];
    wrote.clear();
    await check();
    harness.hear(text, images, textOf(history().findLast((m) => m.role === "assistant" && textOf(m)) ?? { content: "" }));
    // Only the ids of the pictures travel and are saved; the server adds the pictures.
    waiting = setTimeout(giveUp, quiet);
    try {
      await agent.prompt({ role: "user", content: [{ type: "text", text }], ...(images.length && { images }), timestamp: Date.now() });
    } finally {
      clearTimeout(waiting);
      waiting = null;
    }
    const problem = agent.state.errorMessage;
    if (!problem) return false;
    if (halt.signal.aborted && !refusal && !stalled) return true;
    const error = stalled ?? refusal ?? streamError(problem);
    if (error.code === "too_many_steps" && wrote.size) return await tellWhere();
    if (savedCount === savedBefore) {
      agent.state.messages = agent.state.messages.slice(0, before);
      harness.unhear();
      error.undone = true; // the page gives the text back
    }
    throw error;
  }

  /** Ends a message without steps left with what is done and what is missing; the coach itself cannot say it any more. */
  async function tellWhere() {
    const { sections } = await api("GET", `/prds/${prdId}`);
    const named = (which) => SECTIONS.filter(which).map((s) => titlesFor(locale)[s]);
    const text = leftOff(named((s) => wrote.has(s)), named((s) => !sections[s]?.trim()), locale === "zh-CN");
    const last = history().findLast((m) => m.role === "assistant");
    agent.state.messages = [...agent.state.messages, { ...last, content: [{ type: "text", text }], stopReason: "stop", timestamp: Date.now() }];
    await save();
    emit({ type: "message", text });
    return false;
  }

  /**
   * Makes notes of a long conversation's older part, when that is due, and saves
   * them. Runs beside the conversation; the next reply uses what is there.
   */
  const compact = () => (compacting ??= makeNotes().finally(() => (compacting = null)));

  async function makeNotes() {
    for (let failed = 0; failed < NOTE_TRIES; ) {
      try {
        const next = await nextNotes({
          messages: history().slice(0, savedCount),
          notes,
          model: MODEL,
          signal: AbortSignal.timeout(NOTE_TIMEOUT),
          streamFn: proxied("/summary"),
        });
        if (!next) return;
        await api("POST", `/conversations/${conversationId}/summary`, { from: notes.summarySteps, ...next });
        notes = next;
        harness.forgotGuide();
      } catch (e) {
        failed++;
        if (e.status === 409) { // another tab made them
          const now = await api("GET", stateUrl).catch(() => notes);
          if (now.summarySteps <= savedCount) notes = now;
        } else if (failed < NOTE_TRIES) await new Promise((ok) => setTimeout(ok, retryDelay * 4 ** (failed - 1)));
      }
    }
  }

  let reviewing = null; // the promise of the review under way
  const review = () => (reviewing ??= makeReview().finally(() => (reviewing = null)));

  async function makeReview() {
    const prd = await api("GET", `/prds/${prdId}`);
    const read = () => reviewPrd({
      prd, titles: titlesFor(locale), facts: harness.coaching.facts, fieldTopics: harness.fieldTopics(), language: languageOf(locale), model: MODEL,
      streamFn: proxied("/review"),
    });
    emit({ type: "review", state: "started" });
    try {
      const findings = await read().catch(() => new Promise((ok) => setTimeout(ok, 4 * retryDelay)).then(read)); // busy, or lost in thought
      harness.coaching = await api("POST", `/conversations/${conversationId}/review`, { findings });
    } catch (e) {
      emit({ type: "review", state: /no more reviews/.test(e.message) ? "limit" : "failed" });
      throw e;
    }
    emit({ type: "review", state: "done" });
    return harness.coaching.findings;
  }

  /** The first full version made with the coach gets one review unasked, on a later visit if need be. */
  async function reviewFirst() {
    if (projectId || harness.coaching.reviewed || !harness.coaching.facts.length) return;
    const { sections } = await api("GET", `/prds/${prdId}`);
    if (SECTIONS.every((s) => sections[s]?.trim())) await review();
  }

  function stop() {
    halt.abort();
    agent.abort();
  }

  return { prompt, stop, compact, reviewFirst };
}

const aborted = (signal) =>
  new Promise((ok) => (signal?.aborted ? ok() : signal?.addEventListener("abort", ok, { once: true })));

/** An error inside the stream reads "code: message" (agent/browser_stream.go). */
function streamError(text) {
  const [, code, message] = /^([a-z_]+): (.*)$/s.exec(text) ?? [null, undefined, text];
  return new ApiError(null, { error: message, code });
}

function shellTool(shell, { shown, flush }) {
  return {
    name: "bash",
    label: "Shell",
    description: "Run a command in your private shell. Only the first 24000 characters of output are shown.",
    parameters: { type: "object", properties: { command: { type: "string" } }, required: ["command"] },
    execute: async (_id, { command }, signal) => {
      const { stdout, stderr, exitCode } = await shell.bash.exec(command, { signal });
      let text = stdout + stderr + (await flush());
      if (text.length > MAX_OUTPUT) text = `${text.slice(0, MAX_OUTPUT)}\n[cut: ${text.length - MAX_OUTPUT} more characters]`;
      shown(text);
      const { skipped } = await shell.changes();
      if (skipped.length) text += `\n[not kept after this visit, too big or holding another PRD's text: ${skipped.join(", ")}]`;
      if (exitCode) text += `\n[exit code ${exitCode}]`;
      return { content: [{ type: "text", text: text || "(no output)" }], details: {} };
    },
  };
}
