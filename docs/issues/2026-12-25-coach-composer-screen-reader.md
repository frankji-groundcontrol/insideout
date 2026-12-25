# A text box can ignore a click after a button, with a screen reader on

**Status:** resolved 2026-12-25 for the boxes checked (the coach's message box and
the search box in Chats). It predates the browser coach.

## Symptom

On the web, with Flutter's accessibility tree on (a screen reader, or the
"Enable accessibility" button), press a button and then click a text box: the box
lost the focus at once, or after the first letter, and typing went nowhere.
Without the accessibility tree everything worked.

## Cause

The accessibility tree is a second, invisible page. When Flutter's web engine
(3.44) moves an element in it, the browser takes the focus away from any text box
inside that element. Two things moved ours:

- a button's tooltip bubble coming or going puts the whole page in anew;
- a new neighbour in the same list, such as the clear button, moves the box.

## Fix

- `client/lib/theme/quiet_tooltips.dart`: no tooltip bubbles on the web while the
  accessibility tree is on. The names are still read out.
- `CoachHistory` puts the search row and the results in groups of their own.

A new text box beside controls that come and go needs such a group too.
A real screen reader (VoiceOver, NVDA) has not been tried.
