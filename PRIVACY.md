# Privacy notice

InsideOut is open-source software (MPL-2.0) and also runs as a hosted,
multi-user service: the deployment whose address ships as `DefaultBase` in
[server/internal/apiclient/default_base.go](./server/internal/apiclient/default_base.go),
operated by the repository owner. This notice says what the software stores
about you, which outside services it can pass your data to, and how long it
keeps it. It was written on 2026-10-19 from the code in this repository. It
states facts; it names no legal basis and claims no compliance with a
particular law. If you run your own deployment you are the operator: the
services below are the ones you configure, and you are the contact.

## What is stored

Everything is kept in one PostgreSQL schema (`insideout`); row-level security
limits which signed-in user can read which rows. The operator runs the
database and can read all of it.

| Data | What exactly |
| --- | --- |
| Account | E-mail address, username, a salted argon2id hash of your password (never the password), and the avatar address, bio and keywords you choose to add. Also your role, when the address was verified, and created and updated times. |
| Sign-in state | Hashes of refresh tokens and of e-mailed one-time tokens (sign-in link, sign-in code, password reset), each with an expiry. For an invitation: the invited e-mail address, a hash of the code, and who issued and who redeemed it. |
| Workspaces | The name, the members and their roles. |
| Your work | Ideas, projects, project updates, PRDs with their revisions and commits, roadmap nodes and evidence, and proposal decisions: the text you or the coach wrote, each marked with the author's account. |
| Coach conversations | Every message you send and every reply, the coach's tool-call payloads and a rolling summary of the conversation. A run record per message holds your prompt and the reply. Per-call usage telemetry holds the event type, model name, token counts and latency; its columns for request and response text exist, and the current code leaves them empty. |
| Pictures in a coach conversation | The pictures you attach to a message, at most 2048 pixels a side, with their width, height and upload time. The server writes each one anew before storing it, so location, camera details and everything else in the file besides the image itself are dropped. |
| Server log | One line per request: method, path without the query string, status, duration, and your account id when you are signed in. No IP address, no request body. |

Held only in server memory, never in the database: while you have a project
open, your display name and pointer position are visible to the other members
viewing it, and are dropped when you leave or your tab goes quiet; and sign-in
throttling keeps your IP address and the e-mail address you typed for the
length of the throttle window. The web server (nginx) and the hosting platform
keep their own standard access logs, which include IP addresses; this
repository sets no retention for them.

## Who can see it inside the service

- Members of a workspace see its projects and PRDs.
- An idea is visible to its author and to the admins of its workspace, not to
  the other members.
- A coach conversation is visible to its author only.
- Deployment administrators can issue and revoke invitations, and see every
  invitation with its invited address, expiry and status.
- Nothing is public. Apart from the health check, the account entry routes
  (sign-in, registration, password reset, sign-in links and codes) and
  GitHub's webhook, every route needs a signed-in session; there is no share
  link for projects, ideas or PRDs.

## Who else receives data

The software passes your data to an outside service only when the operator has
configured that service. The code can reach these:

| Recipient | What it receives | When |
| --- | --- | --- |
| A model provider chosen by the operator (the default endpoint is Anthropic's API; any service that speaks the Anthropic Messages or OpenAI Responses wire format works) | For a coach turn: the conversation so far, your latest message, the PRD title and section text, the recorded facts and the reviewer's findings, and the newest four pictures in the conversation, but only when the configured model can look at pictures (`INSIDEOUT_LLM_IMAGES`; unset, the server goes by the model's name). Otherwise only the number of pictures is sent. For the review pass: the PRD title, section text and recorded facts. For the roadmap planner: the PRD title and section text, or a project title with one roadmap node's title and description. Your e-mail address and username are not added to these requests. | Only when `INSIDEOUT_LLM_API_KEY` is set. Without it the coach runs offline from templates and nothing leaves the server. |
| Resend, a mail provider | The recipient address, subject and body of sign-in links and codes, password-reset and invitation mails. | Only when `INSIDEOUT_MAIL_API_KEY` is set. Without it no mail is sent, and the server logs the recipient and subject (the body too, if the operator opted in for development). |
| GitHub (`api.github.com`) | The repository you bind to a project, and requests made with the operator's GitHub App credential (an installation token for a private repository, none for a public one); GitHub also calls the server's webhook. What it returns (commits, activity) is stored as project updates. | Only for a project bound to a repository. |

The variables are described in [docs/usage/environment.md](./docs/usage/environment.md).
The web client takes its renderer (CanvasKit) and its fonts from the
deployment's own origin, and the policy its web server sends
([client/nginx.conf](./client/nginx.conf)) lets a page load from that origin
alone, so opening the client sends nothing to a font or renderer host.
The client and the server contain no analytics or advertising code. The
server sets two HttpOnly cookies, `insideout_access` and `insideout_refresh`,
only to keep you signed in. The client also keeps its sign-in tokens and your
language and theme choice on your device, and for up to a day the page you asked
a sign-in link for: in the browser's local storage on
the web, in the system's secure storage in a native build.

## Retention

Today, as built:

- **Your account** is kept. Deleting it does not remove the row. The e-mail
  address, username, password hash, avatar address, bio and keywords are
  overwritten with placeholders that are not your address, and with a password
  hash that does not accept a password. Nothing expires an account on a timer.
- **Work other members rely on** (projects, PRDs, revisions, commits, project
  updates, proposal decisions) is kept until the item or its workspace is
  deleted. After you delete your account it stays attributed to your account
  id. Dropping an idea only marks it dropped; the text stays until you delete
  the account or the workspace is deleted.
- **Ideas** of every status, including dropped ones, are deleted when you
  delete your account.
- **Coach conversations** (every message, tool-call payload and rolling
  summary) are deleted 365 days after the newest message. A conversation with
  no messages is deleted 365 days after the conversation was created. A new
  message resets the clock, so an active conversation is not touched. They are
  also deleted when you delete your account, and when their workspace is
  deleted. The PRD is a separate record and is not deleted on that timer.
- **Pictures** are deleted with the conversation they are in. One that you
  uploaded and never sent is deleted after 24 hours.
- **Run records** (your prompt and the reply) and **usage telemetry** are
  deleted 30 days after they were created, by a routine in the server that
  runs every five minutes, and also when you delete your account.
- **Answers to repeated requests**: when the web client creates something, the
  server keeps its answer, which can hold the text you sent, for 24 hours, so
  that a repeat after a lost connection makes nothing twice. It is also deleted
  when you delete your account.
- **Sign-in sessions, one-time tokens and invitations** are deleted 30 days
  after they expire. Your sessions and one-time tokens are also deleted when
  you delete your account.
- **Logs and backups** follow the hosting platform and the operator's backup
  rotation; database backups hold everything above until rotated.

## Deleting your data

You can edit your profile, delete the project updates you wrote, drop your
ideas, leave a workspace, and delete a workspace you created, which deletes
everything in it: its ideas, projects, PRDs, coach conversations and run
records. A single PRD can be exported as Markdown from its export page. There
is no export of a whole account, and this notice does not require one.

You can delete your account yourself, with your current password and your own
session, not an agent token: on the web, the Delete my account section at the
end of your profile page; in a terminal, `insideout account delete`; or the
request `DELETE /api/v1/me` that both send. That deletes your conversations and messages, run records, ideas of every
status, sessions, one-time tokens and memberships, and overwrites the account
fields described above. It does not delete other members' PRDs, revisions,
commits or projects. A workspace you created that still has another member
stays, and one of those members becomes its creator. A workspace you created
that has no other member is deleted with everything in it.

This notice promises no response time. The decision is recorded in
[docs/issues/2026-10-18-rv4-retention-erasure.md](./docs/issues/2026-10-18-rv4-retention-erasure.md).

## Contact

<!-- Operator: replace <privacy-contact> with a monitored address or a form
URL before announcing a deployment. Never a personal address in this file. -->

Questions and requests about your data: `<privacy-contact>`.

General questions that need no personal data can go to the
[issue tracker](https://github.com/frankji-groundcontrol/insideout/issues),
which is public: do not post personal data there.
