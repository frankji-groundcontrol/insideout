# The coach agent

The coach as an agent in a Web Worker: [Pi](https://github.com/earendil-works/pi)
runs the loop, [just-bash](https://github.com/vercel-labs/just-bash) is its
simulated shell. The design is in
[the plan](../../docs/plans/2026-12-24-coach-browser-agent.md).

The built worker is committed at `client/web/coach/worker.js`, so building or
running the app needs no Node. After changing anything here:

```bash
npm ci
npm test         # the real agent and shell against a small stand-in server
npm run build    # writes ../web/coach/worker.js and LICENSES.txt; commit both
npm run check    # fails when they do not match the source
```

| File | Holds |
| --- | --- |
| `src/worker.js` | messages to and from the page |
| `src/coach.js` | one conversation: restore, check that this tab is current, run, save each step, undo a refused message |
| `src/save.js` | saving again when the server is out of reach, without storing a step twice |
| `src/silence.js` | ending a reply whose connection died |
| `src/commands.js`, `src/shared_commands.js` | the `insideout` command, the only way out of the sandbox |
| `src/workspace.js` | the shell and which files are kept |
| `src/context.js` | how much history one model call carries, and the notes on the rest |
| `src/harness.js` | facts, missing topics, and the gate every draft passes |
| `src/permission.js` | whether the person asked for the change a draft makes |
| `src/guide.js`, `src/fields.js` | how to write each section, and what single industries must settle |
| `src/checks.js`, `src/numbers.js` | checks on a draft that need no model |
| `src/proof.js` | the second agent that finds the person's words behind each line of a draft |
| `src/reply.js` | which sentences of an answer are checked, and the mark behind one without backing |
| `src/asked.js` | which questions the coach has put twice, and keeps to itself from then on |
| `src/plan_harness.js`, `src/plan_checks.js`, `src/plan_view.js` | on a roadmap: where the plan stands, and the rules a list of suggested changes passes |
| `src/plan_commands.js`, `src/plan_prompt.js` | the same command and instructions for the project manager |
| `src/reviewer.js` | the second agent, which reads the finished PRD |
| `src/prompt.js` | what the agent is told |

## Measuring the coach

`eval/` plays 18 invented people who tell a fact only when asked, against a real
server and model, and grades the PRDs. Use a test database that allows sign-up:

```bash
API=http://127.0.0.1:PORT node eval/run.mjs OUT_DIR [scenario ...]
```

`GRADE_ONLY=1` grades the chats already in `OUT_DIR` again. A run takes 10 to 20 minutes. Run it before and after changing the prompt, the
guides or the harness: the results vary a little from run to run.

`API=… node eval/plan.mjs [ROUNDS]` asks the project manager questions with known
answers on a plan made for them. Rules decide what is wrong, no model. Three
rounds take three minutes.

Versions are pinned exactly. Upgrade one at a time: Pi's stream format is
mirrored in `server/internal/agent/browser_stream.go`.
