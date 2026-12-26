# 2026-12-26: The door and lost answers

Decisions 8, 9 and 17 of the [owner's choices](../plans/2026-12-26-owner-choices.md),
and the first gap of its list.

What changed for people:

- When the connection drops while something new is saved, pressing the button
  again no longer makes it twice: an idea, project, workspace, task, update,
  PRD, version, roadmap, observation or picture. The message says so: "No answer
  yet. Try again: nothing is saved twice". The same text can still be saved twice
  on purpose.
- After a sign-out in one tab, the other tabs go to the login page. A tab with
  unsaved text hides its page and asks for the password, as before. Outside the
  PRD and the profile, any text in a field counts as unsaved.
- An emailed sign-in link opens the page you first wanted, in the browser that
  asked for it, for a day. The email does not name the page.
- Eight wrong passwords still lock one account at one address for 15 minutes. The
  whole address locks only after 40, so an office is not locked out by one person.

For operators: migration `20270106130000_kept_answers.sql`. Deploy the server
before the web client when they are on different origins: an older server does not
let the browser send the new header.

Checked: Go tests on real PostgreSQL (a repeat, six at once, another body, another
user, a caller that hangs up, a panic, a crash, the purge, account deletion, row
level security) and Flutter tests with the real router, session and API client over
a scripted network. Not yet seen in a real browser.
