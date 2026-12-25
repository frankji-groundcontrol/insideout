# Leaving the PRD page drops unsaved edits without asking

**Status:** resolved 2026-12-25. It predated the browser coach.

Leaving by the dock, a link, the browser's Back or Log out now asks "Leave without
saving?" (`client/lib/features/prd/unsaved_edits.dart`, called by the route's
`onExit` and the log-out button). Closing or reloading the tab asks in the
browser's own words (`close_tab_web.dart`). Without unsaved text nothing asks. A
session that ends by itself does not ask either: nothing could be saved then.
