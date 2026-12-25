/**
 * Passes `body` on, and fails with what `onSilence` returns once `limit`
 * milliseconds go by without a byte: a dead connection reports nothing itself.
 */
// Not a TransformStream: not every browser tells one that its source was aborted, and the timer would go on.
export function failWhenSilent(body, limit, onSilence) {
  const reader = body.getReader();
  return new ReadableStream({
    async pull(out) {
      let timer;
      const silence = new Promise((_, fail) => (timer = setTimeout(() => fail(onSilence()), limit)));
      try {
        const { done, value } = await Promise.race([reader.read(), silence]);
        if (done) out.close();
        else out.enqueue(value);
      } catch (e) {
        reader.cancel().catch(() => {}); // the server stops the model call
        throw e;
      } finally {
        clearTimeout(timer);
      }
    },
    cancel: (reason) => reader.cancel(reason),
  });
}
