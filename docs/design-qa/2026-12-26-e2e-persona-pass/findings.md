# Findings of the persona walk

Part of [the report](../2026-12-26-e2e-persona-pass.md). Round 1 has 161 entries,
round 2 (ids with R) 66; several people often met the same fault. "Fixed" in
round 1 was seen on the rebuilt app by the retest; "fixed in round 2" has a test
of its own, and only the ones named in the report were also looked at live.

## Newcomer and account

| Id | Weight | Kind | What was seen | Now |
| --- | --- | --- | --- | --- |
| new1 | high | accessibility | Login dialog: Tab from Email goes to buttons hidden behind the dialog, and Enter then opens Register | fixed |
| new2 | high | functional | A fast double click on Create or Cancel in a dialog leaves a white, dead app | fixed |
| new3 | high | functional | A link opened while signed out is forgotten after login | fixed |
| new4 | high | wording | Every register mistake says 'Could not create account. Please try again.' | fixed |
| new5 | high | wording | Deleting an account also deletes one-person workspaces, and the page does not say so | fixed |
| new6 | medium | functional | Reset, sign-in and invitation secrets stay in the address bar and history | fixed |
| new7 | medium | wording | Login says 'Invalid email or password' when the server cannot be reached | fixed |
| new8 | medium | visual | Unknown address shows a red and yellow debug screen | fixed |
| new9 | medium | wording | Joining with a wrong or already used code gives misleading messages | fixed |
| new10 | medium | functional | With Remember me off, reloading the page signs you out | fixed |
| new11 | medium | functional | Create and join dialogs: no cursor in the field, and Enter does nothing | fixed in round 2 |
| new12 | medium | visual | The bottom bar is fully disabled on the dashboard, with no reason given | fixed in round 2 |
| new13 | medium | visual | Yellow 'Delete this workspace' is the loudest button on the workspace board | fixed |
| new14 | medium | functional | Reset page without a token is a dead form, and an expired link offers no way to a new one | fixed |
| new15 | low | functional | Browser Back from the login dialog leaves the site | fixed |
| new16 | low | functional | Profile: vague error for the name, and unsaved edits vanish | fixed |
| new17 | low | visual | Several workspaces push Create, Join and Recent history far down and leave the left side empty | fixed |
| new18 | low | visual | The link to sign up is cut off on phones | fixed |
| new19 | low | functional | The landing page throws a script error while scrolling on a phone | fixed |
| R1.1 | high | regression, layout | The coach button is invisible on wide screens, on PRD and roadmap pages | fixed in round 2 |
| R1.2 | high | privacy, session | After signing out in one tab, another tab still shows the page and can still save | fixed in round 2 |
| R1.3 | medium | regression, keyboard | Password dialogs open without a cursor; typing goes nowhere | fixed in round 2 |
| R1.4 | medium | incomplete fix | The bottom bar is missing after making or joining the first workspace | fixed in round 2 |
| R1.5 | low | keyboard | After a refused Enter the field loses the cursor | fixed in round 2 |
| R1.6 | low | layout | Recent history has a large empty space under its last row | fixed in round 2 |
| R1.7 | low | keyboard | Login and register open without a cursor in the first field | fixed in round 2 |
| R1.8 | low | layout | Page titles are not in line with the page below them | fixed in round 2 |

## PRD author with the coach

| Id | Weight | Kind | What was seen | Now |
| --- | --- | --- | --- | --- |
| aut1 | high | functional | Coach rewrites sections, including the author's own text, when it is only asked a question | fixed |
| aut2 | high | functional | Save does nothing visible when a colleague changed the section; a second Save overwrites the colleague's text | fixed |
| aut3 | high | functional | Save gives no feedback and unsaved text looks the same as saved text | fixed |
| aut4 | high | functional | A click anywhere on an idea card converts it to a PRD at once, and that cannot be undone | fixed |
| aut5 | high | functional | True statements about an attached picture are marked '(I have nothing to back this up)' | better, not complete |
| aut6 | medium | functional | 'Request review' sends an empty PRD with one click and the author cannot take it back | better, not complete |
| aut7 | medium | functional | After converting, the coach stays hidden and then asks what the idea already says | fixed in round 2 |
| aut8 | medium | functional | No search, filter or sort on the ideas wall | fixed |
| aut9 | medium | functional | A stopped or reloaded reply leaves the question without an explanation or a way to resend | fixed |
| aut10 | medium | visual | Tables in the coach window show only the first column | fixed |
| aut11 | medium | functional | A double click on Capture creates the idea twice | fixed |
| aut12 | medium | visual | PRD title is cut on one line and cannot be read in full | fixed |
| aut13 | low | wording | Too long an idea is refused without naming the limit | fixed in round 2 |
| aut14 | low | wording | Coach calls the section 'out of scope' while the page says 'Non-Goals' | fixed in round 2 |
| aut15 | low | visual | The closed coach bubble does not show that the coach is still working | fixed in round 2 |
| aut16 | low | wording | 'Draft the roadmap' is disabled without a reason | fixed |
| aut17 | low | wording | Undo that is refused says 'Save failed', and the message covers the coach's reply box | fixed |
| aut18 | low | visual | The accent line under 'Working version' runs across the whole page | fixed |
| aut19 | low | wording | A colleague is told 'No coach conversation is linked to this PRD yet.' | fixed |
| aut20 | low | functional | Fast scrolling in a long chat raises errors in the console | left |
| R2.1 | high | regression, layout | The closed coach button cannot be seen on any window 900 px or wider | fixed in round 2 |
| R2.2 | medium | regression, layout | The coach that opens by itself covers the page and its main button | fixed in round 2 |
| R2.3 | medium | incomplete fix of aut7 | An idea captured as a title only gets no coach, and the coach asks 'What are you working on?' | fixed in round 2 |
| R2.4 | medium | coach | A simple 'yes, go ahead' ran almost five minutes and ended in 'That took too many steps' | fixed in round 2 |
| R2.5 | medium | coach, too many questions | The coach ends nearly every answer with the same question | fixed in round 2 |
| R2.6 | medium | regression, ideas wall | A new idea vanishes when a search or the Converted switch is active | fixed in round 2 |
| R2.7 | medium | data loss | A click beside the idea dialog, or Escape, throws away typed text without asking | fixed in round 2 |
| R2.8 | low | wrong source | 'Your words' presents the author's own PRD text as a web page | fixed in round 2 |
| R2.9 | low | wrong language | The coach wrote its internal English section name into a Chinese PRD | fixed in round 2 |
| R2.10 | low | layout, from the fix of aut13 | A long captured text makes a huge card that also stretches its neighbours | fixed in round 2 |

## PRD from draft to roadmap

| Id | Weight | Kind | What was seen | Now |
| --- | --- | --- | --- | --- |
| prd1 | blocks | functional | Double-clicking a button in a dialog turns the whole app white | fixed |
| prd2 | high | functional | Snapshot and Request review leave out text that is on screen but not saved | fixed |
| prd3 | high | functional | Save looks dead when the conflict is in a section further down | fixed |
| prd4 | high | functional | Save gives no sign that it worked, and unsaved text is not marked | fixed in round 2 |
| prd5 | high | functional | An English PRD gets a Chinese roadmap | fixed |
| prd6 | medium | functional | When two people rename a PRD, the first title is lost silently | fixed |
| prd7 | medium | functional | Clicking into a long section jumps to its end | fixed |
| prd8 | medium | wording | A section over the limit blocks saving, and the message does not say which or why | fixed |
| prd9 | medium | functional | A viewer can start the AI roadmap draft and is refused only at the end | fixed |
| prd10 | medium | functional | Drafting the roadmap shows no progress, and a double click runs it twice | fixed |
| prd11 | medium | functional | A PRD stays 'Approved' after its text is changed, with no way back to draft | fixed |
| prd12 | medium | functional | Nobody is told about a review request, and approving is hidden in the ⋮ menu | fixed |
| prd13 | medium | visual | Status choices that are not allowed look the same as allowed ones | fixed |
| prd14 | medium | wording | 'Draft the roadmap' is greyed out without saying why | fixed |
| prd15 | medium | functional | History shows that a section changed, but not what changed, when, or by whom | better, not complete |
| prd16 | medium | wording | An old version is called 'Ready for this audience' although it carried open items | fixed |
| prd17 | medium | functional | After a reload the bottom bar is mostly dead on versions, history, audience view and export | fixed |
| prd18 | medium | wording | Export: buttons named 'Download Markdown' and 'Print / Save as PDF' only choose the format | fixed |
| prd19 | medium | visual | Long PRD titles are cut off without a sign | fixed |
| prd20 | low | functional | After a snapshot nothing confirms it, and the version number stays old | fixed |
| prd21 | low | wording | The same thing has several names | fixed |
| prd22 | low | visual | Committed versions: wrong stacking order, and the page does not name the PRD | fixed |
| R3.1 | high | regression, layout | The coach button is invisible on desktop | fixed in round 2 |
| R3.2 | medium | regression, editing | After Save the page jumps to the top and the cursor lands in the title | fixed in round 2 |
| R3.3 | medium | two people, review | An admin can approve text that changed after the page was opened | fixed in round 2 |
| R3.4 | medium | missing feedback | The author is not told that a PRD was approved or rejected, and a rejection has no reason | better, not complete |
| R3.5 | low | wrong text | On a PRD the refusal message says 'Open the task again' | fixed in round 2 |
| R3.6 | low | clumsy | The commit dialog opens without a cursor in the name field | fixed in round 2 |
| R3.7 | low | navigation | 'Version' in the bottom bar leads to Committed versions instead of the PRD | fixed in round 2 |

## Project owner and roadmap

| Id | Weight | Kind | What was seen | Now |
| --- | --- | --- | --- | --- |
| pro1 | high | functional | A fast double click on a dialog button leaves a blank white page | fixed in round 2 |
| pro2 | high | functional | A refused save closes the edit dialog and throws away everything typed | fixed |
| pro3 | high | functional | The status list offers Done for a To do task, but the server always refuses it | fixed |
| pro4 | high | functional | 'Why this is done' is refused without a full stop, and the user is not told | fixed |
| pro6 | medium | functional | The reason given for finishing without evidence is never shown again | fixed |
| pro7 | medium | functional | Move down past the end leaves gaps, so Move up does nothing visible | fixed |
| pro5 | high | visual | Clicking a task shows its title four times, but not its details or an Edit button | fixed in round 2 |
| pro8 | medium | functional | Work in progress is listed under Later, and an overdue task says 'Nothing due' | fixed in round 2 |
| pro9 | medium | functional | The Now list is not sorted by date | fixed |
| pro10 | medium | visual | Mine and a goal's canvas become one long narrow column, and 'Fit the whole flow' does not fit it | fixed |
| pro11 | medium | functional | A deadlock through a parent task is accepted | fixed |
| pro12 | medium | functional | Members are offered edit controls that always fail | fixed |
| pro13 | medium | functional | Updates do not say who did what | fixed |
| pro14 | medium | visual | 'Post an update' sits under the whole feed | fixed |
| pro15 | medium | functional | An observation date that cannot be read is silently replaced by today | fixed |
| pro16 | medium | functional | In suggested changes, unticking and ticking a task again silently drops its links | fixed |
| pro17 | medium | accessibility | The Details dialog has no Close button for a screen reader, and Escape does not close it | fixed |
| pro18 | medium | wording | Edit task: wrong and missing labels, empty status for a validated task | fixed |
| pro19 | medium | functional | Enter does not submit the short dialogs, and the field is not focused | fixed |
| pro20 | medium | wording | The roadmap does not name its project, and both page leads mean nothing to a user | fixed |
| pro21 | medium | functional | The chosen roadmap view is lost on reload and with the app's Back button | fixed |
| pro22 | medium | wording | Repository card: reasons are missing or wrong, and a good save says nothing | fixed |
| pro23 | low | wording | Deleting a task does not name it; deleting an update does not ask | fixed |
| pro24 | low | functional | The Progress card leaves out an inherited owner | fixed |
| pro25 | low | visual | Small overlaps: the alert count is cut off and canvas handles touch titles | fixed |
| R4.1 | high | regression, layout | The coach button is invisible on desktop screens | fixed in round 2 |
| R4.2 | medium | bug | A fast double click on a dialog button still gives a white page when accessibility is on | fixed in round 2 |
| R4.3 | medium | data loss | Two people editing the same field of a task: the later save silently erases the other text | fixed in round 2 |
| R4.4 | medium | missing warning | Deleting a project asks only 'Delete this project?' | fixed in round 2 |
| R4.5 | medium | missing information | The source and date of an observation are asked for but never shown | fixed in round 2 |
| R4.6 | medium | accessibility | A dialog's only footer button does not exist for screen readers | fixed in round 2 |
| R4.7 | medium | accessibility | With accessibility on, a task menu cannot be used or closed with the keyboard | fixed in round 2 |
| R4.8 | low | regression, wrong information | Synced GitHub commits are credited to the person who pressed Sync, as if made just now | better, not complete |
| R4.9 | low | order | Under Later, a parent task stands in the middle of its own sub-tasks | fixed in round 2 |
| R4.10 | low | clumsy wording | Deleting a task with evidence asks twice, the second time in technical words | better, not complete |
| R4.11 | low | input | After Enter on an empty field the cursor is gone | fixed in round 2 |
| R4.12 | low | layout | The zoom chosen in Mine is carried over to Canvas | fixed in round 2 |

## Team of four

| Id | Weight | Kind | What was seen | Now |
| --- | --- | --- | --- | --- |
| tea1 | high | functional | To do to Done is offered but always refused | fixed |
| tea2 | high | visual | In the light theme the headings in task details are invisible | fixed |
| tea3 | high | functional | Other people's changes do not reach Bands or an opened task | fixed |
| tea4 | high | functional | Double click on a dialog button closes the page beneath and leaves a blank page | fixed in round 2 |
| tea5 | high | functional | Remove member and Leave act at once, without asking or saying what is lost | fixed |
| tea6 | high | functional | A removed member can come back with the same code, and the code cannot be changed | fixed |
| tea7 | high | wording | An overdue task says Nothing due, waiting or blocked here | fixed |
| tea8 | medium | wording | Join with a code gives misleading errors | fixed |
| tea9 | medium | functional | Opening a task from an alert does not show what it is about | fixed |
| tea10 | medium | functional | When saving fails, the dialog is already closed and the text is lost | fixed |
| tea11 | medium | functional | An access request cannot be refused, and the asker's page forgets it | fixed |
| tea12 | medium | wording | Outsiders are promised a message that never comes | fixed |
| tea13 | medium | functional | The hand-over note is not in the alert, and handing back is announced wrongly | fixed |
| tea14 | medium | functional | Role changes, removal and deletion reach nobody, and closed pages stay open | better, not complete |
| tea15 | medium | functional | My Work and Deadlines stay old while the bell already counts the new item | fixed |
| tea16 | medium | functional | After Suggest another date the item just disappears | fixed |
| tea17 | medium | wording | Delete workspace does not say what will be lost | fixed |
| tea18 | medium | functional | The updates feed does not say who did it | fixed |
| tea19 | medium | functional | Many dates have to be agreed one by one, and they push messages out of sight | fixed in round 2 |
| tea20 | medium | accessibility | Edit form: wrong and missing labels | fixed |
| tea21 | low | functional | Double click on Keep, Accept or Agree shows an error although it was saved | fixed |
| tea22 | low | visual | A two-digit bell number is cut off by the next button | fixed |
| tea23 | low | wording | The blue bar says urgent for a task that is only late | fixed |
| tea24 | low | wording | Small wrong or confusing names of people | fixed |
| tea25 | low | wording | The roadmap subtitle is a design note, not help | fixed |
| tea26 | low | visual | Small layout faults in this area | fixed in round 2 |
| R5.1 | high | regression, layout | The coach button is invisible on desktop screens | fixed in round 2 |
| R5.2 | medium | incomplete fix, accessibility | With accessibility on, a double click in a question dialog still leaves a white app | fixed in round 2 |
| R5.3 | medium | wrong order | Late work is not first in Now, and a late parent task stands under Later | fixed in round 2 |
| R5.4 | medium | stale page | The open project page does not notice that access was taken away | better, not complete |
| R5.5 | medium | accessibility | Edit and Focus in the task details do not exist for a screen reader | fixed in round 2 |
| R5.6 | low | layout | New messages are still below the screen when dates wait | fixed in round 2 |
| R5.7 | low | regression, layout | The coach that opens by itself covers the main button of a new PRD | fixed in round 2 |
| R5.8 | low | wording | The button in the details that Alerts opens is called only Focus | fixed in round 2 |
| R5.9 | low | stale navigation | The bottom bar points to a deleted or an empty workspace | fixed in round 2 |

## Phone, keyboard, Chinese, other sizes

| Id | Weight | Kind | What was seen | Now |
| --- | --- | --- | --- | --- |
| pho1 | high | visual | Section headings in the task Details window are invisible in the light theme | fixed |
| pho2 | high | functional | Dock steps are grey right after a page loads, although they should work | fixed in round 2 |
| pho3 | high | accessibility | Older PRD versions cannot be chosen with the keyboard | fixed in round 2 |
| pho4 | medium | accessibility | With the accessibility tree on, Escape and arrows do nothing in menus and the time-zone dialog, and Enter can save a wrong value | fixed in round 2 |
| pho5 | medium | visual | PRD title is cut to one line on phones | fixed |
| pho6 | medium | accessibility | Tab order jumps to the dock and coach between PRD sections | fixed in round 2 |
| pho7 | medium | accessibility | The More (three dots) buttons show no keyboard focus; list rows show almost none | fixed |
| pho8 | medium | visual | On phones, scrolling text shows between the top buttons and around the dock | fixed |
| pho9 | medium | functional | Mouse wheel does nothing over the side margins on wide screens | fixed |
| pho10 | medium | visual | Committed version card cuts off its last sections although there is free space | fixed |
| pho11 | medium | wording | Roadmap and evidence intro lines make no sense, in either language | fixed |
| pho12 | medium | wording | Update feed and commit notes stay English in the Chinese interface | fixed |
| pho13 | medium | visual | On a phone, workspace projects sit below settings, time zone and Delete | fixed |
| pho14 | medium | visual | Sign-up link on the login form is cut on phones | fixed |
| pho15 | low | wording | Task dialog titles and labels are wrong or missing | fixed |
| pho16 | low | accessibility | Dialogs start on Close, and some controls have unclear or no accessible names | fixed in round 2 |
| pho17 | low | accessibility | Touch targets under 40px, and dock icons without labels on phones and tablets | better, not complete |
| pho18 | low | visual | Long project titles break inside a word and fill a phone screen | fixed |
| pho19 | low | visual | Titles and buttons sit far from the centred content at 1920 | fixed in round 2 |
| pho20 | low | visual | Progress view hides most tasks without saying so | fixed in round 2 |
| pho21 | low | visual | At 320 wide (200% zoom), top buttons touch and the coach button covers the Canvas tab | fixed in round 2 |
| pho22 | low | functional | Fast scrolling of version history on a phone logs a null error | better, not complete |
| pho23 | low | wording | The same user name has two different labels | fixed |
| R6.1 | high | regression | The coach button is invisible on every window 900 px wide or more | fixed in round 2 |
| R6.2 | medium | incomplete fix (pho2) | Dock steps stay grey for people with more than one workspace | fixed in round 2 |
| R6.3 | medium | accessibility (rest of pho4) | Menus: arrow keys never work, and with accessibility on the open menu cannot be used or closed by keyboard | fixed in round 2 |
| R6.4 | medium | incomplete fix (pho6) | On phones the Tab key visits the coach button between almost all PRD sections and tasks | fixed in round 2 |
| R6.5 | low | console error (pho22, cause found) | Fast scrolling: the null error comes from selectable Markdown text leaving the page | better, not complete |
| R6.6 | low | visual, keyboard | Focus ring of revision rows is clipped | fixed in round 2 |
| R6.7 | low | consistency (rest of pho20) | Progress says nothing is under way while Bands shows the task under Now | fixed in round 2 |
| R6.8 | low | layout | At 320 wide the coach button covers 'Fit the whole flow' on the canvas | fixed in round 2 |
| R6.9 | low | layout | From 600 px up, page text runs behind the top buttons | fixed in round 2 |

## Own agent, CLI, MCP and failures

| Id | Weight | Kind | What was seen | Now |
| --- | --- | --- | --- | --- |
| age1 | blocks | functional | When the session ends while someone is typing, their text is lost without a word | fixed |
| age2 | high | functional | Reloading during a short server or network problem throws the user to the sign-in page | fixed |
| age3 | high | wording | Sign-in says "Invalid email or password" for every problem, also when offline or locked out | fixed |
| age4 | high | functional | AI drafts fail in the browser after 10 seconds, although the server allows 5 minutes | fixed |
| age5 | high | functional | Break down with AI writes Chinese tasks for English users | fixed |
| age6 | high | functional | A wrong number in `roadmap decide --accept` rejects the whole change list for good | fixed |
| age7 | high | functional | Text typed in a dialog is lost when saving fails | fixed |
| age8 | high | functional | Double click or Enter on a slow connection saves an idea two or three times | fixed |
| age9 | high | functional | The Alerts page says "Nothing waits for you" when loading failed | fixed |
| age10 | medium | functional | When data fails to load, the dashboard shows zeros and "Capture your first idea" | fixed |
| age11 | medium | functional | After signing in, a shared link always ends on the dashboard | fixed |
| age12 | medium | functional | No sign of life while AI drafts or a PRD saves, and a second click sends it again | fixed |
| age13 | medium | visual | An unknown address shows a raw red and yellow developer page | fixed |
| age14 | medium | functional | A project's description is shown nowhere | fixed |
| age15 | medium | functional | In Now, overdue tasks are mixed in between tasks due much later | fixed |
| age16 | medium | functional | `prd update --content` and `--desc` are accepted and thrown away | fixed in round 2 |
| age17 | medium | wording | The allowed PRD statuses are written nowhere, so `build` cannot be reached from the docs | fixed in round 2 |
| age18 | medium | functional | The JSON that `build` and `expand` print is refused by build-confirm and expand-confirm | fixed |
| age19 | low | functional | An observation can be dated in the future | fixed |
| age20 | low | wording | Error messages tell CLI and MCP users to clear a field with "", which does nothing there | fixed |
| age21 | low | wording | Asking for help is treated as an error, and `roadmap --help` is unknown | fixed |
| age22 | low | wording | MCP text contradicts the tools: members, and the sign-in code | fixed |
| age23 | low | wording | The first commit says "8 added" when only two sections have text | fixed |
| age24 | low | wording | Several fixed texts do not make sense to a user | fixed |
| age25 | low | wording | AI titles are limited to 12 characters in English too | fixed |
| age26 | low | wording | The audience view gives the wrong reason, and export opens normally for a PRD that does not exist | fixed |
| R7.1 | high | regression, layout | The coach button is invisible in every window from 900 pixels wide | fixed in round 2 |
| R7.2 | high | bug, accessibility | With a screen reader on, a double click on a dialog button still closes the page and leaves a white app | fixed in round 2 |
| R7.3 | medium | bug, slow server | A save that takes longer than 10 seconds is reported as failed although it worked, and trying again makes a duplicate | better, not complete |
| R7.4 | medium | security, promise not kept | After signing out in one tab, other tabs keep working | fixed in round 2 |
| R7.5 | medium | bug, MCP | MCP prd_update reports success and drops the text when the argument has the wrong name | fixed in round 2 |
| R7.6 | medium | wording, sign-in | A sign-in lock lasts 15 minutes, hits everybody at the same internet address, and is announced as 'retry shortly' | fixed in round 2 |
| R7.7 | low | regression, clumsy | No cursor in the password field of 'Your session has ended' and in some other dialogs | fixed in round 2 |
| R7.8 | low | documentation | Help, guide and MCP text describe old PRD status steps | fixed in round 2 |
| R7.9 | low | layout | Dashboard cards of late tasks without sub-tasks show the same name twice | fixed in round 2 |
| R7.10 | low | wording | A failed deletion says 'Save failed' | fixed in round 2 |
| R7.11 | low | clumsy | A roadmap you cannot open still offers the coach and the view buttons | fixed in round 2 |
