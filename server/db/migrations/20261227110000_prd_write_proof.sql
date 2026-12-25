-- What stands behind the plain lines the coach wrote: [{"line", "quote", "from"}],
-- where from is "you" (the person's message), "prd" or "page". It goes with the
-- write, and so with the chat.
ALTER TABLE insideout.agent_prd_writes
  ADD COLUMN proof jsonb NOT NULL DEFAULT '[]' CHECK (jsonb_typeof(proof) = 'array');
