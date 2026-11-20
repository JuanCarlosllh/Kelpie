# Worker preview inside the worker column

Status: ready-for-agent

## Problem Statement

The orchestrator's space shows two side panels. The worker column, on the left or the right, lists the workers. A click on a worker opens a second panel at the right edge of the space, the preview, with the worker's activity or its terminal. That second panel takes 440 pt, or up to 55% of the space, and stays open until the user closes it with its close button.

With both panels open, the conversation with the orchestrator gets squeezed into the middle of the window. The user usually looks at a worker for a moment and then goes back to the conversation, but the preview keeps its room until they remember to close it. Together with the app's sidebar and the inspector, that is too many side panels for one window.

## Solution

The preview at the right edge goes away. The worker column becomes the only side panel of the orchestrator's space, and it navigates.

A click on a worker row slides the list out of the column and slides that worker's preview in. The preview has the same content as today: a header with the worker's title, project, branch and terminal, the Activity and Terminal switch, and then the activity or the worker's real terminal. A back arrow at the leading edge of the preview's header slides the list back in. The conversation keeps all the rest of the space, all the time.

The pinned Orchestrator row works the same way. A click shows the orchestrator's activity in the column, with the same back arrow.

The column keeps one width for the list and the preview, and the user drags it as before. The Bottom placement goes away, because a worker's terminal and activity do not fit in a strip of 300 pt. Left and Right remain, and a stored Bottom choice falls back to Left.

## User Stories

1. As an orchestrator user, I want the worker preview to open inside the worker column, so that the conversation keeps the rest of the space.
2. As an orchestrator user, I want no second side panel in the orchestrator's space, so that the window has fewer columns to scan.
3. As an orchestrator user, I want a click on a worker row to slide forward to that worker's preview, so that I see that I moved from the list into one worker.
4. As an orchestrator user, I want a back arrow at the leading edge of the preview's header, so that I return to the worker list with one click.
5. As an orchestrator user, I want the back slide to move in the opposite direction, so that the motion reads as going back.
6. As an orchestrator user, I want the list to keep its scroll position when I come back, so that I do not hunt for the row I left.
7. As an orchestrator user, I want the preview's header to keep the worker's title, project, branch and terminal, so that I know which worker I look at.
8. As an orchestrator user, I want the Activity and Terminal switch in the preview's header, so that I change views as before.
9. As an orchestrator user, I want the Open Worktree button to stay in the preview's header, so that I can still go to the worker's worktree.
10. As an orchestrator user, I want Command-click on a worker row to still go to its worktree, so that my shortcut keeps working.
11. As an orchestrator user, I want the worker's terminal in the column to be its real terminal, so that I can type into it and unblock the worker.
12. As an orchestrator user, I want a click into the worker's terminal to keep the orchestrator's space selected, so that the click does not take me away.
13. As an orchestrator user, I want the worker's question card between the preview's header and its terminal, so that I can answer it on the Terminal view as before.
14. As an orchestrator user, I want the worker's approval, with its note field, Grant and Refuse, above the activity, so that I can decide from the column.
15. As an orchestrator user, I want Answer… and Review… on a worker row to open the preview on its Activity view, so that the question or the approval shows at once.
16. As an orchestrator user, I want Open Terminal on a worker's question card to open the preview on its Terminal view, so that I can answer a prompt that only the terminal takes.
17. As an orchestrator user, I want a worker chip in an orchestrator reply to open that worker's preview in the column, so that a mention takes me to the worker.
18. As an orchestrator user, I want a chip for another worker to change the shown preview in place, so that I do not see a slide back and forth.
19. As an orchestrator user, I want the pinned Orchestrator row to open the orchestrator's activity in the column with the same back arrow, so that both previews behave the same.
20. As an orchestrator user, I want the unseen count on the Orchestrator row to clear when I open its activity, so that the count still means new entries.
21. As an orchestrator user, I want the column to go back to the list when the previewed worker leaves, so that I never look at a worker that is gone.
22. As an orchestrator user, I want the column to show the same preview when I come back to the orchestrator's space from another space, so that I keep my place.
23. As an orchestrator user, I want the column to reopen the previewed worker after a relaunch, so that I continue where I left off.
24. As an orchestrator user, I want the worker's terminal to show in its own worktree when I select that worktree, so that the terminal still lives in one place.
25. As an orchestrator user, I want the column to keep one width for the list and the preview, so that the conversation does not reflow when I open or close a preview.
26. As an orchestrator user, I want to drag the column's inner edge while a preview shows, so that I can widen the worker's terminal when I need more room.
27. As an orchestrator user, I want the worker's terminal to keep its size during the slide, so that the worker's program does not redraw on every frame of the animation.
28. As an orchestrator user, I want the slide to stay inside the column, so that nothing moves over the conversation.
29. As an orchestrator user with the column on the right, I want the preview to open in that right column, so that the side I chose stays the side I look at.
30. As an orchestrator user with the column on the left, I want the preview to open in that left column, so that the worker's terminal sits next to the app's sidebar.
31. As an orchestrator user who chose Bottom before, I want the workers to show as a left column after the update, so that I get a working layout with no extra step.
32. As an orchestrator user, I want Settings and the header band's placement menu to offer only Left and Right, so that I never pick a layout that the preview does not support.
33. As an orchestrator user, I want the conversation to use the full width between the column and the inspector, so that long replies and tables have room.
34. As an orchestrator user, I want Grant Approval, Refuse Approval and Nudge Orchestrator in the Orchestrator menu to act on the worker that the column shows, so that the menu keeps its meaning.
35. As an orchestrator user, I want the Control Panel overlay to cover the column and its preview, so that the board looks the same as before.
36. As an orchestrator user, I want the worker column and its preview to show only in the orchestrator's space, so that other spaces keep their full width.
37. As an orchestrator user with a narrow window, I want the conversation to keep a usable minimum width, so that the column never squeezes it away.
38. As a user with Reduce Motion on, I want the column to change between the list and the preview without a slide, so that the interface does not move.
39. As a VoiceOver user, I want the back arrow to read as "Back to Workers", so that I know where it goes.
40. As a VoiceOver user, I want the preview to stay one group named after the worker, so that I find it the same way as before.
41. As an agent driving Kelpie, I want `orchestrator.preview` to keep its arguments, so that my scripts still open, switch and close the preview.
42. As an agent driving Kelpie, I want `state` to keep reporting `preview`, `previewTab` and `previewsOrchestrator`, so that I can confirm what the column shows.
43. As an agent driving Kelpie, I want a screenshot to show the preview inside the column, so that I can check the layout.

## Implementation Decisions

- **The worker column moves into the terminal stack.** Every terminal surface stays a direct subview of `TerminalStack` for its whole life, and the preview shows the worker's real terminal, as ADR 0005 decides. Today the column is a SwiftUI view beside the stack in `MainView`, so the stack cannot place a surface inside it. The stack now owns the column: it reserves the column at its left or right edge, hosts the column's SwiftUI content in a hosting view, as it already does for the conversation and the preview's header, and lays out the panes or the conversation in the rest. `MainView` drops its own column and shows only the stack below the header band.
- **One column view with two pages.** The column hosts one SwiftUI view with two pages. The list page is today's dashboard content: the pinned Orchestrator row, the clone boxes and the worker groups. The preview page is today's preview content: the header, the approval box, the prompt slot and the activity. The preview page shows when the model has a preview, and the list page otherwise. No new navigation state is added: the previewed worker, the flag for the orchestrator's activity and the preview tab in the window model already say what shows.
- **The right-edge region goes away.** The stack no longer splits 440 pt, or up to 55%, off its right edge. On the Terminal tab it places the prompt card and the worker's surface inside the column, below the preview's header, with today's rules: the card takes at most half of the room, and the surface takes the rest. On the Activity tab, and for the orchestrator's activity, the column's hosting view draws everything and the stack places no surface.
- **Slide.** Opening a preview from the list pushes: the list slides out toward the leading edge, and the preview slides in from the trailing edge. Back does the opposite. A change from one preview to another, such as a chip for another worker or the Activity and Terminal switch, changes the content in place without a slide. Both pages stay alive during the slide, and the list page is moved off and hidden rather than rebuilt, so it keeps its scroll position. The SwiftUI content slides inside the column, which clips it. The worker's surface is not part of the slide: it shows when the slide in ends, and it hides when the slide out starts. A surface is a sibling of the column in the stack, so it would draw over the conversation if it moved with the slide, and its size never changes during the animation. Under Reduce Motion the column changes pages without a slide.
- **Back arrow.** The preview's header loses its close button and its "Worker Preview" or "Orchestrator Activity" label. In their place, a back button with a left chevron sits at the leading edge of the header's top row. It runs `orchestrator.preview` with no arguments, the same command the close button runs today, so the button, the menus and the socket share one path. Its tooltip and accessibility label read "Back to Workers". The Open Worktree button stays at the trailing edge of a worker's header.
- **One width.** The column keeps one width for both pages: 320 pt by default, 260 to 520 pt by drag, kept in the layout file as `workerColumnWidth`. The drag handle works on both pages. The panes keep their minimum width of 240 pt, as today. The conversation's width does not change on navigation.
- **The Bottom placement goes away.** `WorkerPlacement` keeps Left and Right. A stored `bottom` reads as Left through the existing fallback for an unknown value. The setting's choice row and the header band's placement menu list Left and Right, and the setting's note and keywords drop the word bottom. The column is always beside the panes, so the worker row and the approval and clone boxes keep only their column layout, and the strip layout with its height cap of 300 pt goes away.
- **The row selection fill goes away.** The list is hidden while a preview shows, so the fill that marks the previewed row has nothing to mark.
- **Unchanged contracts.** `orchestrator.preview` keeps its arguments and its errors. `state` keeps `preview`, `previewTab` and `previewsOrchestrator` on the orchestrator. The layout file keeps `previewedWorker`. The preview still closes when its worker leaves the list, and it still shows only while the orchestrator's space is selected and the Control Panel is hidden. Focusing the worker's surface still selects nothing.
- **Docs.** The orchestrator feature file changes in the same commit. Its Dashboard, Preview, Worker prompts, Header band and Orchestrator menu paragraphs describe the column with its two pages, the slide, the back arrow, and only Left and Right.

## Testing Decisions

- **What a good test does.** It drives the terminal stack the way the window does, through its show call with a pane layout, the views and a guest, and it checks the frames and visibility of real views. It never checks SwiftUI internals or animation timing. Tests check the settled layout after the stack lays out.
- **Main seam: the terminal stack's layout.** A new suite sits next to the existing focus tests of the terminal stack and uses the same setup: a real window, the stack, and plain AppKit views as surfaces. It covers these cases:
  - With no preview, the column takes its width at the edge of the placement, the panes or the conversation take the rest, and no guest surface shows.
  - With a worker on the Terminal tab, for Left and for Right, the worker's surface lies inside the column below the header, and the panes keep the same frame as without a preview.
  - With a worker on the Activity tab, or with the orchestrator's activity, no surface shows and the panes keep their frame.
  - With a question card, the surface shrinks by the card's height, and the card never takes more than half of the room below the header.
  - A saved column width outside 260 to 520 pt is clamped, and the panes never get less than their minimum width.
  - A change of placement moves the column to the other edge.
  - Outside the orchestrator's space, or under the Control Panel, there is no column and the panes take the full bounds.
- **Existing tests that change.** The placement tests check that only Left and Right exist and that a stored `bottom` reads as Left. The placement menu test runs over the remaining cases. Settings model tests that list the placement's choices follow.
- **Existing tests that stay.** The preview request tests, because the command keeps its arguments. The saved layout preview tests, because a relaunch still reopens the previewed worker.
- **Prior art.** The terminal stack focus tests for the window setup. The worker placement menu tests for a model method that runs a command through the registry.
- **In the running app.** As the repo's guide says, after asking the user: run the app, open a worker's preview with the preview command on each tab, take a screenshot, close it with the same command, and take another. Check the slide and the back arrow by eye on both placements. The smoke run is not needed, because no launch, session or socket behaviour changes.

## Out of Scope

- A separate width for the preview page.
- A keyboard shortcut for the back arrow.
- Back and Forward of the window's history stepping through previews.
- Showing more than one worker at a time.
- Any change to what the preview shows, such as its activity entries or its header fields.
- Any change to the conversation, the Control Panel, or the header band other than its placement menu.

## Further Notes

- ADR 0005 still holds. The worker's terminal stays in its worktree's space and shows in the orchestrator's space as a guest of the terminal stack. Only its place changes, from the right edge to the worker column.
- Moving the column from the SwiftUI layout into the terminal stack is a structural change that is hard to reverse. Record it in a new ADR next to ADR 0005 during the work.
- At the default width the worker's terminal is narrower than the old preview of 440 pt. The user chose one shared width, so dragging the column is the way to get more room.
- The worker-dashboard-placement spec added the placement. This spec partly reverses it by removing Bottom.
