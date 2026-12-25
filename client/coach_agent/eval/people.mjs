// Invented people with accounts on the test server, and the model playing them.
import { Agent, streamProxy } from "@earendil-works/pi-agent-core";
import { createApi } from "../src/api.js";
import { textOf } from "../src/context.js";

export const apiBase = `${process.env.API}/api/v1`;
if (!/^http:\/\/127\.0\.0\.1:\d+\/api\/v1$/.test(apiBase)) throw new Error("API must be a test server on 127.0.0.1");

/** A new account with a PRD made from an idea, as the app makes one. */
export async function account(role, title) {
  const email = `eval-${role}-${crypto.randomUUID()}@example.test`;
  const anyone = createApi({ apiBase, getToken: async () => "" });
  const { accessToken } = await anyone("POST", "/auth/register", { email, password: crypto.randomUUID(), username: role });
  const person = createApi({ apiBase, getToken: async () => accessToken });
  const ws = await person("POST", "/workspaces", { title: "Eval" });
  const idea = await person("POST", `/workspaces/${ws.id}/ideas`, { title, content: "" });
  const made = await person("POST", `/ideas/${idea.id}/convert`, {});
  const prdId = made.prdId ?? made.prd?.id ?? made.id;
  let agent = { expiresAt: 0 };
  const getToken = async () => {
    if (!(Date.parse(agent.expiresAt) - Date.now() > 60_000)) agent = await person("POST", "/agent/token", {});
    return agent.accessToken ?? agent.token;
  };
  const conversationId = made.conversationId ?? (await person("POST", `/prds/${prdId}/conversation`, {})).id;
  return { person, getToken, conversationId, prdId };
}

/** The same model without tools, playing someone else. */
export async function actor(role, systemPrompt) {
  const { getToken, conversationId } = await account(role, role);
  const agent = new Agent({
    initialState: { systemPrompt, messages: [], tools: [], model: { id: "server", name: "server", api: "openai-responses", provider: "insideout", input: ["text"], cost: {}, contextWindow: 1e5, maxTokens: 4e3 } },
    streamFn: async (m, c, o) => streamProxy(m, c, { ...o, authToken: await getToken(), proxyUrl: `${apiBase}/conversations/${conversationId}` }),
  });
  return (text) => patiently(async () => {
    const before = agent.state.messages.length;
    await agent.prompt(text);
    const said = textOf(agent.state.messages.at(-1)).trim();
    if (!agent.state.errorMessage && said) return said;
    agent.state.messages = agent.state.messages.slice(0, before);
    throw new Error(agent.state.errorMessage || `the ${role} said nothing`);
  });
}

export async function patiently(work) {
  for (let left = 4; ; left--) {
    try {
      return await work();
    } catch (e) {
      console.error(e.message);
      if (!left) throw e;
      await new Promise((ok) => setTimeout(ok, 15_000)); // the limit is per minute
    }
  }
}
