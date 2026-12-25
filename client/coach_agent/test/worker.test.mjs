// The built worker with only what a browser's worker has: Node's own globals
// would hide a dependency on them.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { test } from "node:test";
import vm from "node:vm";

test("the built worker starts without Node", async () => {
  const sent = [];
  const self = vm.createContext({
    console, queueMicrotask, structuredClone, TextEncoder, TextDecoder, URL, URLSearchParams, Blob, AbortSignal, AbortController, Event, EventTarget, ReadableStream, performance, crypto,
    setTimeout, clearTimeout, setInterval, clearInterval, atob, btoa, fetch, Response, Request, Headers, postMessage: (m) => sent.push(JSON.parse(m)),
  });
  vm.runInContext("globalThis.self = globalThis", self);
  vm.runInContext(await readFile(new URL("../../web/coach/worker.js", import.meta.url), "utf8"), self);
  self.onmessage({ data: JSON.stringify({ type: "init", apiBase: "http://x/api/v1", conversationId: "c", prdId: "p", locale: "en" }) });
  await new Promise((ok) => setTimeout(ok, 20));
  assert.deepEqual(sent, [{ type: "token" }]);
});
