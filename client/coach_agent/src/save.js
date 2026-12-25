/**
 * Appends to the saved conversation. A server that is out of reach is tried
 * again after each of `delays`, so a short outage does not cost a reply.
 */
export async function saveState(api, url, body, delays) {
  for (let tries = 0; ; tries++) {
    try {
      return await api("POST", url, body).catch(async (e) => {
        // An earlier try may have been stored and only its answer lost.
        if (e.status !== 409 || !tries || !holds(await api("GET", url), body)) throw e;
      });
    } catch (e) {
      if (tries === delays.length || !(e.status === 0 || e.status >= 500)) throw e;
      await new Promise((ok) => setTimeout(ok, delays[tries]));
    }
  }
}

function holds(state, { after, messages }) {
  const [last, ours] = [state.messages.at(-1), messages.at(-1)];
  return state.messages.length === after + messages.length && last?.timestamp === ours?.timestamp && last?.role === ours?.role;
}
