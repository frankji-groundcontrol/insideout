import { Agent, streamProxy } from "@earendil-works/pi-agent-core";
import { ApiError, apiError } from "./api.js";
import { insideoutCommand, SECTIONS } from "./commands.js";
import { nextNotes } from "./compact.js";
import { fitContext, textOf } from "./context.js";
import { createHarness, withStatus } from "./harness.js";
import { languageOf, systemPrompt } from "./prompt.js";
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

const NOTE_TRIES = 3;
const NOTE_TIMEOUT = 120_000; // of one try
const NOTE_WAIT = 90_000; // the longest a reply waits for notes
const SAVE_DELAYS = [1_000, 3_000, 9_000]; // before trying a save again
const SILENCE = 40_000; // of a reply; the server sends something every 15 seconds

/**
 * The coach for one conversation: restores it, runs the agent and saves every
 * step. `emit` tells the page what happens; `fetchStream` is the transport.
 */
export async function createCoach({
  api, apiBase, getToken, conversationId, prdId, locale, emit,
  retryDelay = 2_000, saveDelays = SAVE_DELAYS, silence = SILENCE,
}) {
  const stateUrl = `/conversations/${conversationId}/state`;
  const proxyUrl = `${apiBase}/conversations/${conversationId}`;
  const harness = createHarness({ api, prdId, conversationId });
  const [state] = await Promise.all([api("GET", stateUrl), harness.load()]);
  const onRead = (texts) => {
    shell.keepOut(texts);
    harness.sawOther(texts);
  };
  const product = insideoutCommand({ api, prdId, conversationId, emit, onRead, harness, review: () => review() });
  const shell = createWorkspace(state.files, [product.command]);
  let savedCount = state.messages.length;
  let notes = state; // its summary and summarySteps
  let compacting = null; // the promise of the notes being made
  let waited = false; // this message has waited for notes once
  let refusal = null; // why the server refused a model call or a save
  let halt = new AbortController(); // of the current message; Stop aborts it

  const agent = new Agent({
    initialState: {
      systemPrompt: systemPrompt(locale),
      messages: state.messages,
      model: MODEL,
      tools: [shellTool(shell, product.shown)],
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

  // streamProxy keeps only the text of a refusal; the page needs its code.
  const plainFetch = globalThis.fetch;
  globalThis.fetch = async (url, init) => {
    if (!url.endsWith?.("/api/stream")) return plainFetch(url, init);
    if (url !== `${proxyUrl}/api/stream`) return plainFetch(url, { ...init, credentials: "omit" }); // for the notes
    try {
      const res = await plainFetch(url, { ...init, credentials: "omit" });
      if (!res.ok) {
        refusal = await apiError(res.clone());
        return res;
      }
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

  agent.subscribe(async (event) => {
    if (event.type === "message_update" && event.assistantMessageEvent.type === "text_delta") {
      emit({ type: "delta", text: event.assistantMessageEvent.delta });
    }
    if (event.type !== "message_end" || event.message.role === "user") return;
    const { message } = event;
    if (message.role === "assistant") {
      const cut = message.stopReason === "error" || message.stopReason === "aborted";
      const text = textOf(message);
      if (cut && !text) {
        agent.state.messages.pop(); // nothing was said: not a step worth keeping
        // prompt() decides about the user's message; after a failed save, do not try again.
        if (message.stopReason === "error" || refusal) return;
      }
      if (text) emit({ type: "message", text });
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

  async function prompt(text, images = []) {
    if (text.length > MAX_MESSAGE) throw Object.assign(new ApiError(400, { error: "message too long", code: "message_too_long" }), { undone: true });
    const before = agent.state.messages.length;
    const savedBefore = savedCount;
    refusal = null;
    halt = new AbortController();
    waited = false;
    await check();
    harness.hear(text, images);
    // Only the ids of the pictures travel and are saved; the server adds the pictures.
    await agent.prompt({ role: "user", content: [{ type: "text", text }], ...(images.length && { images }), timestamp: Date.now() });
    const problem = agent.state.errorMessage;
    if (!problem || (halt.signal.aborted && !refusal)) return;
    const error = refusal ?? streamError(problem);
    if (savedCount === savedBefore) {
      agent.state.messages = agent.state.messages.slice(0, before);
      harness.unhear();
      error.undone = true; // the page gives the text back
    }
    throw error;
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
      prd, facts: harness.coaching.facts, fieldTopics: harness.fieldTopics(), language: languageOf(locale), model: MODEL,
      streamFn: proxied("/review"),
    });
    const findings = await read().catch(() => new Promise((ok) => setTimeout(ok, 4 * retryDelay)).then(read)); // busy, or lost in thought
    harness.coaching = await api("POST", `/conversations/${conversationId}/review`, { findings });
    emit({ type: "review" });
    return harness.coaching.findings;
  }

  /** The first version with every section gets one review unasked. */
  async function reviewFirst() {
    if (harness.coaching.reviewed || reviewTried) return;
    const { sections } = await api("GET", `/prds/${prdId}`);
    if (!SECTIONS.every((s) => sections[s]?.trim())) return;
    reviewTried = true;
    await review();
  }
  let reviewTried = false;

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

function shellTool(shell, shown) {
  return {
    name: "bash",
    label: "Shell",
    description: "Run a command in your private shell. Only the first 24000 characters of output are shown.",
    parameters: { type: "object", properties: { command: { type: "string" } }, required: ["command"] },
    execute: async (_id, { command }, signal) => {
      const { stdout, stderr, exitCode } = await shell.bash.exec(command, { signal });
      let text = stdout + stderr;
      if (text.length > MAX_OUTPUT) text = `${text.slice(0, MAX_OUTPUT)}\n[cut: ${text.length - MAX_OUTPUT} more characters]`;
      shown(text);
      const { skipped } = await shell.changes();
      if (skipped.length) text += `\n[not kept after this visit, too big or holding another PRD's text: ${skipped.join(", ")}]`;
      if (exitCode) text += `\n[exit code ${exitCode}]`;
      return { content: [{ type: "text", text: text || "(no output)" }], details: {} };
    },
  };
}
