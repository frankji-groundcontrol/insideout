# 2026-12-25 — The coach as a bubble, its rendering, pictures and search

Implementation: [changelog](../changelogs/2026-12-25-browser-coach-panel.md).

| The user said | What was done | Files |
| --- | --- | --- |
| "I do not want users to feel the sandbox (even though our agent is running inside the sandbox). just make the coach a bubble to be clicked to pop-up, move and resize, and close" | A bubble at the bottom right opens a window to drag, resize and close; full screen on a phone. While it works the page shows a short plain line such as "Thinking...", never commands or files. | [coach_window.dart](../../client/lib/features/prd/coach_window.dart), [coach_bubble.dart](../../client/lib/features/prd/coach_bubble.dart) |
| "markdown rendering, you should check it, also mermaid" and "sheets, graphs, all different rendering, test them" | Headings, lists, tables, code and all Mermaid diagram kinds are drawn, checked in Chromium, WebKit and Firefox. | [rich_markdown.dart](../../client/lib/widgets/rich_markdown.dart), [diagram/](../../client/lib/widgets/diagram/) |
| "it is so heavy, if it is so heavy to use a package then implement on your own" | The two packages were taken out again; our own painters replace them. | the same |
| "image uploading should be allowed" | Choose, paste or drop up to 4 pictures; the coach looks at them. | [coach_pictures.dart](../../client/lib/features/prd/coach_pictures.dart), [coach_picture_row.dart](../../client/lib/features/prd/coach_picture_row.dart) |
| "also chat history manangement" | Chats lists, opens, renames and deletes; New chat starts one. | [coach_history.dart](../../client/lib/features/prd/coach_history.dart) |
| "please add search box" | A search box on top of Chats, over titles and messages. | the same |
