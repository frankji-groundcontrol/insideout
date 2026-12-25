/** An answer the server refused, or no answer at all (status 0). */
export class ApiError extends Error {
  constructor(status, body) {
    super(body.error ?? `HTTP ${status}`);
    this.status = status;
    this.code = body.code;
    this.retryAfterSeconds = body.retryAfterSeconds;
    this.problems = body.problems; // of a refused list of changes
  }
}

export async function apiError(res) {
  return new ApiError(res.status, await res.json().catch(() => ({})));
}

/** Calls our API with the short-lived agent token `getToken` resolves to. */
export function createApi({ apiBase, getToken }) {
  return async (method, path, body, timeout = 30_000) => {
    const token = await getToken();
    let res;
    try {
      res = await fetch(apiBase + path, {
        method,
        credentials: "omit",
        signal: AbortSignal.timeout(timeout),
        headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
        body: body && JSON.stringify(body),
      });
    } catch {
      throw new ApiError(0, { error: "the server could not be reached" });
    }
    if (!res.ok) throw await apiError(res);
    return res.status === 204 ? null : res.json();
  };
}
