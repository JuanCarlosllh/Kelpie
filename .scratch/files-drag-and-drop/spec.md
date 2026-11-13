# Files drag and drop and multiple selection

Status: ready-for-agent

## Problem Statement

The Files section of the inspector now has a row menu that creates, renames, duplicates and trashes entries, but it cannot move them. To move a file into another folder, the user must rename it by hand in a terminal or go to Finder. The list also selects only one row at a time, so every action works on one entry. Moving or trashing ten files means ten round trips through the menu. The user wants to drag files onto folders, as in Finder and every editor, and to select several rows with the usual Mac shortcuts so one drag or one menu action covers them all.

## Solution

The Files section allows several selected rows. ⌘-click adds or removes a row, ⇧-click selects a range, ⇧↑ and ⇧↓ extend the selection, and ⌘A selects every row the list shows. A plain click still selects one row and opens a file, as it does today.

The user can drag one row, or the whole selection, onto a folder row to move the entries into that folder. A drop on a file row lands in the folder that holds the file, and a drop on the empty area lands in the folder of the space. While dragging, a collapsed folder opens after the pointer rests on it, as Finder's spring-loaded folders do. The list highlights the folder that will receive the drop and refuses a drop that cannot happen, such as a folder into itself. After the move, the list shows the entries in their new folder, still selected.

The row menu follows the selection. A right click on a selected row acts on every selected row, and shows only the items that make sense for several entries: Copy, Copy Path, Copy Relative Path, Duplicate, Reveal in Finder and Move to Trash. A right click on a row outside the selection acts on that row alone, as in Finder.

Every move runs one new registry command, `files.move`, so the socket and the tests reach the same action as a drop.

## User Stories

1. As a user, I want to drag a file onto a folder in the Files section, so that I can move it without leaving Kelpie.
2. As a user, I want to drag a folder onto another folder, so that I can reorganise a project's layout.
3. As a user, I want to drop onto a file row and have the entry land beside that file, so that I need not aim for the folder row exactly.
4. As a user, I want to drop onto the empty area below the rows and have the entry land in the folder of the space, so that I can move something back to the top.
5. As a user, I want the folder that will receive the drop highlighted while I drag, so that I know where the entry will land.
6. As a user, I want a collapsed folder to open when I hold the pointer over it while dragging, so that I can drop deep in the tree in one gesture.
7. As a user, I want the list to refuse dropping a folder into itself or into one of its own folders, so that I never create an impossible move.
8. As a user, I want a drop into the folder that already holds the entry to do nothing, so that a slip of the hand changes nothing.
9. As a user, I want a move refused with a clear message when the target folder already holds an entry of the same name, so that I never overwrite a file by accident.
10. As a user, I want a move of several entries to change nothing when any name clashes, so that I never end up with half a move.
11. As a user, I want the moved entries to show in their new folder at once, still selected, so that I can see the result and keep working on them.
12. As a user, I want the target folder to open after a drop, so that the moved entries are visible.
13. As a user, I want to drag rows of a filter result onto a folder that the result shows, so that I can gather files I found by name.
14. As a user, I want ⌘-click to add a row to the selection or remove it, so that I can pick scattered files.
15. As a user, I want ⇧-click to select every row between the selected row and the clicked one, so that I can pick a run of files.
16. As a user, I want ⇧↑ and ⇧↓ to extend the selection from the keyboard, so that I need not reach for the mouse.
17. As a user, I want ⌘A to select every row the list shows while the list has the focus, so that I can act on a whole folder's contents.
18. As a user, I want a ⌘-click or ⇧-click to only change the selection and never open a file or toggle a folder, so that building a selection has no side effects.
19. As a user, I want a plain click to keep selecting one row and opening a file, so that the list behaves as it does today.
20. As a user, I want dragging a selected row to drag the whole selection, so that one gesture moves every selected entry.
21. As a user, I want dragging a row outside the selection to drag only that row, so that I can move one file without losing my selection.
22. As a user, I want Return with several rows selected to open each selected file, so that I can open a group of files at once.
23. As a user, I want a right click on a selected row to act on every selected row, so that one menu action covers the selection.
24. As a user, I want a right click on a row outside the selection to act on that row alone, so that the menu never surprises me.
25. As a user, I want the menu for several rows to offer only Copy, Copy Path, Copy Relative Path, Duplicate, Reveal in Finder and Move to Trash, so that I never see an item that cannot apply to many entries.
26. As a user, I want Copy on several rows to put every file on the clipboard, so that I can paste them all into Finder or an agent prompt.
27. As a user, I want Copy Path and Copy Relative Path on several rows to copy one path per line, so that I can paste a list into a command or a prompt.
28. As a user, I want Duplicate on several rows to copy each entry next to itself, so that I can branch several files at once.
29. As a user, I want Reveal in Finder on several rows to select them all in one Finder window, so that I can find them together.
30. As a user, I want Move to Trash on several rows to trash them all in one step, so that cleaning up is quick.
31. As a keyboard user, I want ⌘⌥C, ⌘⌥⇧C and ⌘⌫ to act on the whole selection, so that the shortcuts match the menu.
32. As a keyboard user, I want F2 to rename only when one row is selected, so that rename never guesses which row I meant.
33. As a user, I want to drag a file from the list into Finder or a terminal and get a copy or its path, never a move, so that dragging out cannot take files out of the project by surprise.
34. As a user, I want the folder of the space itself never to be draggable, so that I cannot move the project away.
35. As an agent driving Kelpie, I want `files.move` with the paths to move and the target folder, answering with the new paths, so that I can move files and check the result over the socket.
36. As an agent driving Kelpie, I want the multi-entry commands to accept several paths, so that I can drive every menu action of a selection over the socket.
37. As an agent driving Kelpie, I want `state` to report the selected rows, so that I can check a selection.
38. As a user, I want the socket unable to move entries out of, or into a place outside, the folder of the space, so that a stray command cannot touch the rest of my disk.
39. As a VoiceOver user, I want the selection count announced and the menu to act on the selection, so that I can use multiple selection without seeing it.

## Implementation Decisions

- **One command for every move.** A new descriptor `files.move` takes `paths`, the absolute paths to move, one per line, and `into`, the target folder. It answers with the new paths. A drop runs exactly this command through the registry, as AGENTS.md requires for every user action.
- **Lists of paths travel one per line.** File names often hold commas and almost never hold line breaks, so a newline-separated `paths` argument carries several entries. The commands that the menu runs on a selection accept `paths` as an alternative to `path`: `files.copy`, `files.copyPath`, `files.duplicate`, `files.trash` and `files.showInFinder`. Passing both is refused. A single `path` keeps working everywhere.
- **The disk port gains a move.** `FileChanging` gets a method that moves several entries into one folder and returns their new paths. It checks every name in the target folder before moving anything, and refuses the whole move when one clashes. `DiskFiles` in KelpieStore implements it with `FileManager`. If a move fails part way, it stops and reports which entries already moved.
- **The drop rule is plain KelpieCore code.** A small pure type decides, from the dragged paths and the row under the pointer, which folder receives the drop and whether the drop is allowed. A folder row receives, a file row gives its folder, and no row gives the folder of the space. A drop is refused when a dragged folder would land in itself or below itself, and is a no-op when every entry already sits in the target. Name clashes are left to the disk port, which knows the disk.
- **Paths are checked as before.** Each moved path goes through the existing check that the entry lies below the folder of the space and is not the root. The target goes through the existing folder check. Links are not followed for a move, as for rename and trash, because the move acts on the entry itself.
- **The outline allows multiple selection.** The outline turns on AppKit's multiple selection, which brings ⌘-click, ⇧-click, ⇧-arrows and ⌘A. The click handler opens or toggles only on a plain click with one row selected. Return opens every selected file and ignores folders.
- **The menu takes a list of rows.** The pure menu function takes the targeted rows instead of one row. With one row it returns today's menu. With several it returns only the multi-entry items, each running one command with every path. The coordinator targets the selection when the clicked row is selected, and the clicked row alone otherwise, as Finder does. Without a click, it targets the selection.
- **Shortcuts follow the menu.** ⌘⌥C, ⌘⌥⇧C and ⌘⌫ run on the selection. F2 runs only with one row selected.
- **Dragging uses the outline's own drag source and drop target.** Each row writes its file URL to the pasteboard, so other apps receive files. Inside the app the operation is move. Outside the app the only offered operation is copy, so Finder copies and a terminal pastes the path. Drops that come from other apps are refused in this spec. The drop retargets any position between rows to the folder that holds it, because the list sorts by name and has no manual order.
- **Spring-loaded folders.** Hovering a collapsed folder during a drag opens it through the existing expand path, so the tree reads it as when the user opens it.
- **After a move.** The window reads again the source folders and the target folder, and the filter listing while a filter is on, through the existing reread. It opens the target folder and selects the moved rows at their new paths once the reload shows them. Open tabs of moved files are not retargeted, as with rename.
- **State.** `filesPanel` gains `selected`, the selected rows as relative paths in outline order, in the same form as `rows`.
- **The Scratchpad has no folder,** so it has no drag, no drop and no move, and every command keeps failing there with the existing message.
- **Single path for the move.** `files.move` accepts a single `path` as well as `paths`, like the other Files commands.
- **VoiceOver count.** VoiceOver's selection count comes from AppKit's outline, with no code of ours.
- **Drags inside the app.** A drag inside the app offers move only, so editor tabs do not accept a dragged row.
- **Docs.** `docs/features/files-and-markdown.md` describes the selection keys, the drag and drop rules, `files.move`, the `paths` argument and the new `selected` field, in the same commit as the behaviour.

## Testing Decisions

- **Good tests check what a caller sees.** They run a request or a port method and check the disk, the menu's item list, the command that ran with its arguments, or the paths a drop chose. They never inspect view internals or private state.
- **Seam one, the disk port.** The move is tested against real temporary folders in the KelpieStore tests, modelled on the existing disk adapter tests: one entry, several entries, a folder with contents, a clash that moves nothing, and a missing entry.
- **Seam two, KelpieCore requests and the drop rule.** `files.move` and the `paths` argument of the multi-entry commands are tested like the existing Files request tests: one path per line, both `path` and `paths` refused, a path outside the root, the root itself, and a target that is a file. The drop rule gets its own pure tests: folder row, file row, empty area, a folder into itself, a folder into its own child, and a no-op drop.
- **Seam three, the outline coordinator.** Modelled on the existing outline menu and rename tests, with windows kept alive until each test ends. A drop on a folder row runs exactly one `files.move` with the dragged paths and that folder. A refused drop runs none. The menu on a selected row of a multi-selection lists only the multi-entry items and runs each command once with every selected path. The menu on an unselected row targets that row alone. A ⌘-click runs no open. The drop tests use a small stub that conforms to AppKit's dragging info protocol, in the spirit of the existing project and terminal drag tests.
- **By hand.** Spring-loaded folders, the drop highlight, dragging out to Finder and a terminal, and VoiceOver are checked in the running app.
- **Final run.** The test targets of KelpieCore, KelpieStore and KelpieUI filtered to the Files suites, plus `make lint`.

## Out of Scope

- Drops from other apps into the Files section, such as dragging a file in from Finder.
- Option-drag to copy instead of move.
- Paste of copied files inside the list.
- Undo of moves.
- Retargeting open tabs of moved files.
- Using `git mv`. A move is a plain disk move, and git sees it as a delete and an add until the user stages it.

## Further Notes

- This builds on the Files row menu spec in `.scratch/files-row-menu/spec.md`, which listed drag and drop and multiple selection as out of scope. The disk port, the path checks, the reread after a change and the in-place rename all come from that work.
- A move across volumes, possible through a linked folder, becomes a copy and a delete inside `FileManager`, which is slower but correct.
