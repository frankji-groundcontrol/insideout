# Functions and use cases of the persona walk

Part of [the report](../2026-12-26-e2e-persona-pass.md). "First" is the result
before the fixes, "Again" lists what was walked on the rebuilt app after round 1.

## Newcomer and account

### Functions

- Landing page: Start shaping, Log in, language and theme switch, step tour
- Register (email, display name, password, invitation code when the server needs it, ?invite= link)
- Log in with password, show/hide password, remember me
- Log in by emailed link or 6-digit code; notice when the server sends no mail
- Forgot password; reset page (web or CLI code); magic-link page; dead-link states
- Privacy notice link
- Sign-in gate for deep links; browser back/forward
- First-run dashboard: start card, step chips, stat tiles, create workspace, join with a code
- Workspace board: code to share, new project, edit, delete, ideas, settings
- First idea, then convert to PRD
- Profile: name, bio, keywords, urgent-mail switch
- Site admin: sign-up mode and invitations (on Profile)
- Log out, also with other tabs open
- Delete account with password
- 404 and missing-item pages

### Use cases, first walk

| Who | Goal | Result |
| --- | --- | --- |
| Nina, newcomer | Create an account | partly |
| Nina | First workspace, idea, PRD and project | partly |
| Lee, returning member | Log in with the keyboard only | fail |
| Mia, member | Open a shared roadmap link while signed out | fail |
| Mia | Wrong password, then the right one | pass |
| Lee | Remember me on and off | partly |
| Lee | Recover access | partly |
| Sam, invited | Join a team with a code | partly |
| Sam | Edit the profile | partly |
| Lee, two tabs | Log out in one tab | pass |
| Throwaway accounts | Delete the account | partly |
| Visitor on a phone (390x844), dark and light | Landing, register, login, dashboard, profile | partly |

### Walked again

| Goal | Result |
| --- | --- |
| Create an account | pass |
| First workspace, idea, PRD and project | partly |
| Log in with the keyboard only | pass |
| Open a shared roadmap link while signed out | pass |
| Wrong password, then the right one | pass |
| Remember me on and off | pass |
| Recover access | partly |
| Join a team with a code | pass |
| Edit the profile | pass |
| Session ends while editing | pass |
| Log out in one tab | fail |
| Delete the account | pass |
| Landing, register, login, dashboard, workspace, ideas, profile | pass |

## PRD author with the coach

### Functions

- Capture an idea (field, Enter or button), private to its author
- Ideas wall: cards, edit title/content, drop with confirmation, convert to PRD, open PRD (no search, filter or sort exists)
- PRD desk: title and eight sections, click to edit, Markdown reading view, manual Save
- Draft/In review/Approved/Rejected status, Request review, Draft the roadmap (only when approved), Audience view, More menu (history, versions, export, snapshot, access)
- Warning on leaving with unsaved edits (in-app and browser back)
- Conflict choice when a section changed meanwhile (Use the other version / Keep mine)
- Coach bubble and window: open, close, move, resize, unread mark; full width on a phone
- Coach drafts sections from what was said, marks OPEN QUESTION / Proposed / [ASSUMPTION]
- Change cards with Undo and 'Your words' quotes
- Coach reads other PRDs and shows 'Read:' links (open in a new tab)
- Web search with linked sources
- Attach pictures
- Markdown, tables, Mermaid flowcharts and pie charts in replies
- Stop a reply; unsent text is restored after a reload
- Chats: new, list, search in messages, reopen, rename, delete
- Automatic review once every section is filled: Show, Fix it, Keep as is
- Marker '(I have nothing to back this up)' on statements without a source

### Use cases, first walk

| Who | Goal | Result |
| --- | --- | --- |
| Mia, member | Capture ideas quickly, including mistakes | partly |
| Mia, member | Turn an idea into a PRD | partly |
| Mia with 30 ideas | Find an old idea | fail |
| Mia, author | Let the coach draft three sections from a few facts | pass |
| Mia, author | Ask the coach a question without changing the PRD | fail |
| Mia, author | Ask about another PRD | pass |
| Mia, author | Look up prices on the web in a table | partly |
| Mia, author | See a flow and a pie chart | pass |
| Mia, author | Show the coach a picture | partly |
| Mia, author | Stop a reply and carry on | partly |
| Mia, author | Reload during a reply | partly |
| Mia and the coach | Edit the same section at the same time | pass |
| Mia and Olive | Edit the same section at the same time | fail |
| Mia, author | Leave with unsaved text | pass |
| Mia, author | Manage chats | pass |
| Mia, author | Use the quality review | pass |
| Mia, author | Tempt the coach to invent facts | pass |
| Mia, author | Request a review | fail |
| Mia on a phone, Olive on a desktop | Open the PRD and the coach | partly |

### Walked again

| Goal | Result |
| --- | --- |
| Capture ideas quickly, including mistakes | partly |
| Turn an idea into a PRD | partly |
| Find an old idea | pass |
| Let the coach draft three sections from a few facts | pass |
| Agree with 'yes, go ahead' | partly |
| Fill in the rest of the PRD | pass |
| Ask the coach a question without changing the PRD | pass |
| See risks as a table | pass |
| Show the coach a picture | partly |
| Stop a reply and carry on | pass |
| Reload during a reply | pass |
| Look something up on the web | pass |
| Edit the same section at the same time | pass |
| Leave with unsaved text | pass |
| Manage chats | partly |
| Use the quality review | partly |
| Request a review and take it back | pass |
| Ask, have sections written, ask for a shorter one | partly |
| Open the PRD and the coach | partly |

## PRD from draft to roadmap

### Functions

- Edit PRD title and 8 Markdown sections on the desk (click to edit, reads as formatted text)
- Save changed sections; leave-without-saving prompt
- Conflict choice when another person changed the same section (use the other / keep mine)
- Save a version snapshot with an optional note
- Revision history: list of snapshots and commits with their full text
- Commit a named version with audience, change summary and decision note
- Committed versions stack, version picker, readiness gaps per audience, which sections changed, carried open items
- Audience view for Decision, Management, Delivery, Validation
- Export Markdown (full or per audience) and a print page
- Request review; admin approves or rejects; rejected goes back to draft
- Draft a roadmap from an approved PRD, review the draft, apply or replace
- Tasks listed under the PRD section they come from; 'section changed since' mark; Mark as checked
- Page access: view, edit, manage
- PRD list on the workspace page with status and project
- Not offered in UI or API: delete a PRD, move a PRD to or from a project, restore a revision, compare two revisions' text

### Use cases, first walk

| Who | Goal | Result |
| --- | --- | --- |
| Mia (author) | Edit a section and save | partly |
| Mia | Save a snapshot with a note while the last edit is not saved yet | fail |
| Mia, then Olive | Send for review with an unsaved edit | fail |
| Mia and Lee | Both edit the same section at the same time | pass |
| Mia and Lee | The same conflict in the last section (Risks) | fail |
| Mia and Lee | Both rename the PRD | fail |
| Mia | Double-click a dialog button | fail |
| Mia | Commit several versions and look back | partly |
| Mia | Work in a very long PRD | partly |
| Mia | Empty PRD | pass |
| Mia | Share the PRD | partly |
| Olive (admin) | Approve and build a roadmap | partly |
| Olive | Build again on an existing roadmap | pass |
| Mia and Olive | A PRD change reaches the tasks | pass |
| Lee (view only) | Read, but not change | partly |
| Mia | Leave with unsaved text | pass |
| Mia | Reload on versions, history, audience view or export | partly |
| Mia | Delete a PRD, or move it to another project | fail |

### Walked again

| Goal | Result |
| --- | --- |
| Edit a section and save | partly |
| Save a revision with a note while the last edit is not saved | pass |
| Send for review with an unsaved edit | pass |
| Both edit the last section, then save | pass |
| Both rename the PRD | pass |
| Double-click dialog buttons | pass |
| Commit several versions and look back | pass |
| Commit at the same second (new) | pass |
| Work in a very long PRD | pass |
| Share: four audience views, Markdown, print | pass |
| Get a review request, approve or reject | partly |
| Resubmit after a rejection (new) | partly |
| Mia takes the PRD back while Olive approves (new) | pass |
| Build the roadmap, then build again over it (new) | pass |
| The coach writes while Mia edits the same section (new) | pass |
| Find the coach on the PRD page | fail |
| Read, but not change | pass |
| Open a restricted PRD (new) | pass |
| Leave with unsaved text, or save without a connection | pass |
| Chinese interface (new) | pass |
| Edit on a phone (new) | pass |

## Project owner and roadmap

### Functions

- Project page: header, owner, Roadmap / Edit project / Access / Delete buttons, link to its PRD
- Edit project: name, description, status, owner
- GitHub card: save repository, sync now, download insideout.yaml
- Evidence of finished tasks (batches of five, Show more)
- Updates feed: post Progress / Blocker / Note, edit, delete, load older, accept or reject proposals
- Roadmap views: Progress, Bands, Canvas, Mine (or the person in charge's view)
- New item (goal), Add sub-task, Next step, Add a step after, Add a parallel step
- Task menu: open as tree, details, edit, move up/down, break down with AI, depends on, PRD section, record observation, mark validated, delegate, hand back, access, delete
- Edit task: title, details, acceptance, owner, status, deadline set/change/clear, reason when an agreed date moves
- Done without evidence asks for a one-sentence reason; done tasks can be marked validated
- Canvas: pan, wheel and button zoom, fit, link handle drag for dependencies, loop display, live cursors, who is here
- Node windows: open, move, resize, stack, close with Escape, open as page, breadcrumb re-root; double click opens the task's own roadmap
- Task page /projects/:id/roadmap/:nodeId with breadcrumb and 'whose view' banner
- Dependency picker: search, add, remove, refusal of a direct loop
- Plan coach: quick questions, chat, chat list, suggested changes with ticks, accept, turn down, undo

### Use cases, first walk

| Who | Goal | Result |
| --- | --- | --- |
| Olive, project owner | Add a goal | partly |
| Olive | Edit a task fully: title, details, acceptance, owner, status, past date | pass |
| Olive | Recover from a mistake in the edit form | fail |
| Olive | Finish and validate a task | partly |
| Olive | Clear a deadline | partly |
| Olive | Reorder tasks | fail |
| Olive | Link steps on the canvas by drag and drop | pass |
| Olive | Try a circular dependency | partly |
| Olive | Zoom, pan and use windows | partly |
| Olive | Work in a project with 87 tasks, nine levels deep | partly |
| Olive | Delete a branch | partly |
| Olive | Connect a repository with a wrong address | partly |
| Olive | Post, edit and delete an update | partly |
| Mia, member | Read the project and touch Olive's items | fail |
| Olive | Plan with the coach (5 messages, real model) | partly |
| Mia on a phone, 390x844 | Look at the roadmap and open a task | pass |

### Walked again

| Goal | Result |
| --- | --- |
| Add a goal | pass |
| Edit a task and recover from mistakes | pass |
| Finish and validate a task | pass |
| Reorder tasks | pass |
| Link steps on the canvas and try a loop | pass |
| Work in a project with 82 tasks | pass |
| Connect a repository and sync | pass |
| Post, edit and delete an update | pass |
| Plan with the coach (2 messages, real model) | partly |
| Break down with AI and add the sub-tasks | pass |
| Agree, suggest and move a deadline | pass |
| Delegate, hand back, live changes, restricted task | pass |
| Edit the same task at once | partly |
| Read the project and touch Olive's items | pass |
| Look at the roadmap, open and edit a task, open the coach | pass |
| Delete a project | partly |

## Team of four

### Functions

- Create a workspace, join one with a code, see and copy the code in settings
- Member roles: make manager, make member, make owner (hand over the workspace), remove a member, leave
- Delete a workspace (owner only)
- Restrict a project, page or task, and give named people access
- Ask for access to a closed page or a hidden blocker, with a reason
- Let somebody view it straight from the alert
- Hand a task to somebody with a note, hand it back, see the assignment history
- Set a deadline, agree to it, suggest another date with a reason, accept or keep, move an agreed date with a reason
- Ask urgently for help on a task, see has read / has not read, withdraw
- Bell with count, Alerts page (waiting for your answer, late, messages), Mark as read and Mark all as read
- Before you start pop-up for urgent and late items
- Blue bar on top of pages while an urgent or late item waits
- My Work: tree, by date, waiting on others, details panel, focus
- Deadlines page: by date, by person, by project, next 7 days filter
- Finish a task with one sentence why
- Live progress and who-is-here on the roadmap
- Project updates feed
- Closed page for outsiders, with Ask for access

### Use cases, first walk

| Who | Goal | Result |
| --- | --- | --- |
| Olive (owner) | Bring two people into the team and give Mia more rights | partly |
| Olive (owner) | Remove Lee from the team for good | fail |
| Lee (member) | See only what he may see in a restricted project | pass |
| Lee and Olive | Ask for access and get it | partly |
| Olive to Lee | Hand over a task with a note and get it back | partly |
| Lee and Olive | Agree on a date | partly |
| Lee (blocked) and Mia | Get urgent help | partly |
| Mia (manager) | Start the day with several urgent and late items | pass |
| Mia (manager) | Mark a small To do task as finished | fail |
| Lee (member) | Find his work for today | partly |
| Olive (owner) | See all deadlines and what is late | partly |
| Olive and Mia at the same time | See each other's changes | fail |
| Outsider | Open a link he was sent | partly |
| Lee, removed while a page is open | Understand that he has no access any more | fail |
| Mia (new owner) | Hand over and delete the workspace | partly |

### Walked again

| Goal | Result |
| --- | --- |
| Bring people into the team and give Mia more rights | pass |
| Remove Lee for good | pass |
| See only what he may see in a restricted project | pass |
| Ask for access and get an answer | pass |
| Hand over a task with a note and get it back | pass |
| Agree on a date | pass |
| Get urgent help | pass |
| Start the day with late items | pass |
| Mark a small To do task as finished | pass |
| Find his dates for today | partly |
| See all deadlines and what is late | partly |
| See each other's changes | pass |
| Open a link he was sent | pass |
| Understand that he has no access any more | partly |
| Take over and delete the workspace | pass |
| Open the coach on a roadmap or a PRD | fail |

## Phone, keyboard, Chinese, other sizes

### Functions

- Landing page, sign up, log in (password, e-mail link, e-mail code), forgot password
- Switch language (English / Chinese) and light / dark theme on every page
- Top-left back/home block and top-right utility buttons (coach, alerts, language, theme, profile)
- Loop dock: Capture, Ideas, Roadmap, Evidence, Version, Commit
- Dashboard with workspaces, capture card and recent history
- My work, Deadlines, Alerts, Profile
- Workspace page: share code, projects, edit, time zone, delete; workspace settings
- Ideas: capture, open, card menu, turn into a PRD
- Project page: details, PRD list, update feed
- Roadmap: Progress, Bands and Canvas views; new item, task menu, task details window, edit, delete
- PRD desk: title, sections, status, More menu, coach panel
- PRD version history: snapshots, compare, restore
- Committed versions with audience selector, audience view, export
- Keyboard use: Tab, Enter/Space, Escape, focus return

### Use cases, first walk

| Who | Goal | Result |
| --- | --- | --- |
| Owner on a phone (360x740, 390x844) | Look through every main page and reach the last item | partly |
| Owner on a phone | Use the task window, edit dialog, menus and coach | partly |
| New visitor on a phone, English and Chinese | Read the landing page and reach log in / sign up | partly |
| Chinese-speaking member on a phone | Use the app in Chinese | partly |
| Keyboard-only user | Create a task, delete a task, open and close the coach | pass |
| Keyboard-only user | Compare or restore an older PRD version | fail |
| Keyboard-only user | Move from one PRD section to the next | partly |
| User with the accessibility tree on (what a screen reader uses) | Open a menu or the time-zone dialog, then leave with Escape | fail |
| Tablet user (768x1024) and small laptop (1024x700) | Use every main page | partly |
| Large desktop user (1920x1080) | Read and scroll the main pages | partly |
| User at 200% zoom (tested as a 320x568 viewport) | Use the main pages | partly |
| Any member | Move on with the dock right after opening a page | fail |

### Walked again

| Goal | Result |
| --- | --- |
| Look through every main page and reach the last item | partly |
| Use the task window, edit dialog, menus, commit, access and coach | pass |
| Read the landing page and reach log in / sign up | partly |
| Use the app in Chinese | pass |
| Create a task and use a menu | partly |
| Open an older PRD version | partly |
| Move from one PRD section to the next | partly |
| Open a menu or the time-zone dialog, then leave with Escape | fail |
| Use the PRD desk, history and versions | partly |
| Read, scroll and find the coach | fail |
| Use the main pages | partly |
| Move on with the dock right after opening a page | partly |

## Own agent, CLI, MCP and failures

### Functions

- CLI help, version, unknown command, per-verb usage, exit codes, JSON output on stdout
- CLI account: register, login (password / code / magic), logout, whoami, forgot and reset password, profile update, account delete, setup and setup --check
- CLI workspaces: list, create, show, update, delete, join, members, member role and remove
- CLI ideas: list, create, update, delete, convert to PRD with a language
- CLI PRDs: list, show, update title/sections/status, snapshot, revisions, readiness, commit, versions, audience view, export (Markdown, print HTML)
- CLI projects: create, update, delete, updates feed with paging, add/edit/delete an update, link a repo, guide, sync
- CLI roadmap: list, show, add, update, move, delete, depend, undepend, delegate, hand back, steps, glance, mine, progress, presence, check, validate, evidence, link to a PRD section
- CLI deadlines (list, suggest, accept, decline), alerts (read), urgent request and withdraw
- CLI AI drafts: build, build-confirm, expand, expand-confirm
- CLI agent work: agent-context, checkpoint, propose, proposal decide, change lists (propose, list, decide, undo)
- MCP server over stdio: 63 tools once signed in, 9 auth tools before sign-in, agent-scope token, one-node root limit, data fence around results
- Browser: error state with Retry, save-failed bar, page-closed state with Ask for access, unknown address page
- Browser: session renewal, return to sign-in when the session ends, warning before leaving unsaved PRD text
- Browser: agent work shown on the project feed, roadmap, PRD tasks and coach change list

### Use cases, first walk

| Who | Goal | Result |
| --- | --- | --- |
| Agent owner in the terminal | Sign in, look around, sign out | pass |
| Agent owner in the terminal | Turn an idea into a PRD and commit it | partly |
| Agent owner in the terminal | Plan the roadmap | partly |
| Mia (task owner) and Olive (manager), CLI | Agree a new date | pass |
| Outsider and ordinary member, CLI | Be stopped where not allowed | pass |
| Agent owner in the terminal | Have AI draft a plan and apply it | partly |
| Agent owner in the terminal | Review a change list | fail |
| AI agent over MCP | Use every group of tools | pass |
| Olive in the browser | See what the agent did | partly |
| Olive in the browser, API answers 500 or offline | Understand the problem and retry | fail |
| Olive in the browser, session ends while typing | Not lose text | fail |
| Olive in the browser, slow server | One action per click | fail |
| Lee signing in | Know why sign-in fails | fail |
| Anyone with a bad link | Get back on track | partly |
| Team with a lot of data | Work at normal speed | pass |

### Walked again

| Goal | Result |
| --- | --- |
| Sign in and look around | pass |
| Turn an idea into a PRD and commit it | pass |
| Have AI draft a plan and apply it | pass |
| Review a change list | pass |
| Roles, delegating, being stopped | pass |
| Use the tools | partly |
| See what the agent did | partly |
| Understand the problem and keep the text | pass |
| Not lose text | pass |
| One action per click | partly |
| Know why sign-in fails | partly |
| Get back on track | pass |
| Get an answer or a way on | pass |
| Sign out everywhere | fail |
