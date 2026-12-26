// The page and this worker talk in JSON strings (client/lib/coach_agent/).
import { ApiError, createApi } from "./api.js";
import { createCoach } from "./coach.js";

const emit = (message) => postMessage(JSON.stringify(message));

let token = null; // { token, expiresAt }; the page mints it, we never store it
let waiting = [];
async function getToken() {
  if (token && Date.parse(token.expiresAt) - Date.now() > 60_000) return token.token;
  return new Promise((resolve, reject) => {
    waiting.push({ resolve, reject });
    if (waiting.length === 1) emit({ type: "token" });
  });
}

function onToken(next) {
  const queue = waiting;
  waiting = [];
  if (next.token) token = next;
  for (const w of queue) next.token ? w.resolve(next.token) : w.reject(new ApiError(next.status ?? 0, { error: "no session" }));
}

function fail(error) {
  const { message, status, code, retryAfterSeconds, undone = false, reload = false } = error;
  emit({ type: "failed", error: message, status, code, retryAfterSeconds, undone, reload });
}

let coach;
onmessage = async ({ data }) => {
  const message = JSON.parse(data);
  try {
    switch (message.type) {
      case "token":
        return onToken(message);
      case "init":
        coach = await createCoach({ ...message, api: createApi({ ...message, getToken }), getToken, emit });
        emit({ type: "ready" });
        void coach.compact();
        return void coach.reviewFirst().catch(() => {});
      case "prompt":
        emit({ type: "done", stopped: await coach.prompt(message.text, message.images) });
        void coach.compact();
        return void coach.reviewFirst().catch(() => {}); // unasked, so nobody waits for it
      case "stop":
        return coach.stop();
    }
  } catch (error) {
    fail(error);
  }
};
