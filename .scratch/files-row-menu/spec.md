# Files row menu

Status: ready-for-agent

## Problem Statement

The Files section of the inspector only lists files. A click opens a file or toggles a folder, and that is all a row can do. To create, rename, duplicate or delete a file, to copy its path, or to open it somewhere else, the user must leave Kelpie for Finder or a terminal. The user wants the context menu that other agentic development environments offer on each row of their file explorer.

## Solution

A right click on a row of the Files section opens a context menu for that row. The menu holds, in this order:

| Group | Item | Shortcut | Rows |
|---|---|---|---|
| Create | New File | | every row and the empty area |
| Create | New Folder | | every row and the empty area |
| Copy | Copy | | every row |
| Copy | Copy Path | ⌘⌥C | every row |
| Copy | Copy Relative Path | ⌘⌥⇧C | every row |
| Copy | Duplicate | | every row |
| Open | Open | | files |
| Open | Open in Browser | | files |
| Open | Open With, a submenu of the installed editors | | every row |
| Open | Reveal in Finder | | every row |
| Change | Rename | F2 | every row |
| Change | Move to Trash | ⌘⌫ | every row |

A separator sits between groups. A right click on the empty area below the rows shows only New File and New Folder, which create in the folder of the space. The shortcuts act on the selected row while the file list has the keyboard focus.

Every item runs a command of the registry, so the socket and the tests reach the same actions.

## User Stories

1. As a user, I want to right click a file or folder in the Files section and get a menu, so that I can act on it without leaving Kelpie.
2. As a user, I want the right-clicked row to be the target even when another row is selected, so that the menu never acts on the wrong file.
3. As a user, I want New File on a folder row to create a file inside it, and on a file row to create a sibling, so that the new file lands where I am looking.
4. As a user, I want New Folder to follow the same rule, so that both items behave alike.
5. As a user, I want a new file or folder to appear with its name ready to edit, so that I name it in place as in Finder.
6. As a user, I want to right click the empty area and create a file or folder at the top of the space, so that an empty or collapsed tree is still usable.
7. As a user, I want Copy to put the file on the clipboard, so that I can paste it in Finder, a terminal or an agent prompt.
8. As a user, I want Copy Path to copy the absolute path as text, so that I can paste it into a command.
9. As a user, I want Copy Relative Path to copy the path relative to the folder of the space, so that I can cite the file to an agent working there.
10. As a user, I want Duplicate to create a copy next to the original with Finder's naming, so that I can start a new file from an existing one.
11. As a user, I want Open to do what a click does, so that the menu offers the default action too.
12. As a user, I want Open in Browser to show a file in a browser tab of Kelpie, so that I can preview HTML, SVG, PDF and images.
13. As a user, I want Open With to open that one file or folder in an installed editor, so that I can jump to my editor at the right place.
14. As a user, I want Reveal in Finder to select the entry in a Finder window, so that I can find it on disk.
15. As a user, I want Rename to edit the name in place, so that I rename as in Finder.
16. As a user, I want Escape to cancel a rename and Return to commit it, so that editing behaves as everywhere on macOS.
17. As a user, I want a rename to an existing or invalid name refused with a clear message, so that I never overwrite a file by accident.
18. As a user, I want Move to Trash to move the entry to the Trash, so that I can put it back from Finder.
19. As a user, I want the list to show the result of each action at once, so that I do not press Refresh.
20. As a user, I want the same menu on the rows of a filter result, so that I can act on a file I found by name.
21. As a keyboard user, I want ⌘⌥C, ⌘⌥⇧C, F2 and ⌘⌫ to act on the selected row, so that I do not need the mouse.
22. As a keyboard user, I want Return to keep opening the selected file, so that filter, arrow down, Return still opens a file.
23. As an agent driving Kelpie, I want each action as a registry command with a `path` argument, so that I can drive and verify the feature over the socket.
24. As a user, I want the socket unable to trash, rename or open files outside the folder of the space, so that a stray command cannot touch the rest of my disk.
25. As a VoiceOver user, I want the menu reachable with the standard context menu gesture on the selected row, so that I can use every action.

## Implementation Decisions

- **Orca's menu is the model, Kelpie's vocabulary is the wording.** View File becomes Open. Open in Orca Browser becomes Open in Browser. Open in becomes Open With, the title the More menu already uses. Delete becomes Move to Trash, because that is what it does.
- **Return keeps opening.** The reference menu binds Rename to Return. Kelpie already opens the selected row on Return, and the filter flow depends on it, so Rename takes F2.
- **No Paste.** Copy writes to the general pasteboard for other apps. Duplicate covers copying inside the tree.
- **One target per menu.** The outline keeps single selection. The menu targets the clicked row, or the root folder on the empty area. The Scratchpad has no folder, so it has no menu.
- **Commands.** New descriptors in the built-in commands and handlers in the app commands, next to the existing files commands:
  - `files.newFile [path=FOLDER]` and `files.newFolder [path=FOLDER]` create `untitled` or `untitled folder` with a number when taken, in the folder or the root, and answer with the new path.
  - `files.rename path=P name=NAME`, `files.duplicate path=P` and `files.trash path=P`.
  - `files.copy path=P` and `files.copyPath path=P [relative=true]`.
  - `files.openInBrowser path=P`.
  - `files.showInFinder [path=P]` and `files.openWith app=ID [path=P]` gain an optional path. Without it they keep acting on the folder of the space.
- **Paths are checked against the folder of the space.** The repository rule says a command opens only what the UI shows. Every `path` must be absolute, must lie inside the root of the Files section after resolving `..`, and must exist. The root itself is refused by rename, duplicate and trash. All commands fail for the Scratchpad with the existing message.
- **A new port for changing files.** KelpieCore gets a small protocol for the five disk changes: create a file, create a folder, rename, duplicate and trash. The adapter lives in KelpieStore and uses `FileManager`, with `trashItem` for the Trash. The window gets it through its initializer and `AppDelegate` wires it, like the other ports. The naming rules, such as `untitled 2` and `name copy 2.ext`, and the name checks, such as empty names, slashes and clashes, are plain KelpieCore code with their own tests.
- **The menu is data first.** A pure function in KelpieUI turns a row, or no row, plus the installed editors into the list of items, separators and submenus, in the shape of the worker row menu. The outline's `NSMenu` is built from that list in a menu delegate, as the Source Control outline does. Each item runs its command through the model.
- **The list reloads after each change.** After a change the window reads the touched folder again, and reads the listing again while a filter is on, as Refresh does. Nothing watches the disk yet, and this spec does not change that.
- **Inline naming.** The name field of a row becomes editable only while a rename is in progress. Committing runs `files.rename`. New File and New Folder create the entry, wait for the reload, select the row and start the same rename.
- **Open in Browser loads a local file.** Browser tabs accept only http and https today. This command alone may give a tab a file URL, and only for a file inside the root. The page gets read access to the folder of the space and no further. The address field and `browser.open` keep refusing file URLs.
- **Open tabs are not retargeted.** A tab of a renamed or trashed file behaves as it does today when the file disappears on disk.
- **`state` does not change.** `filesPanel.rows` already shows the result of each change.
- **Clear the filter on create.** New File and New Folder from the menu clear the filter through `files.filter`, so the new row shows and can be named. Over the socket the filter stays.
- **Open folders on socket create.** `files.newFile` and `files.newFolder` open the target folder and its parents, so the list shows the result.
- **Commit on leaving the field.** Leaving the rename field commits the name, as Finder does.
- **Hidden and ignored entries.** The socket may name entries the list hides, because the check is "inside the folder of the space", not "shown".
- **Links.** Rename, Duplicate and Move to Trash act on a link itself, broken or not. The commands that read or open an entry follow it, and refuse it when its real target lies outside the real folder of the space.
- **Docs.** Each ticket updates `docs/features/files-and-markdown.md` in the same commit, and `browser.md` for Open in Browser. Commands that bring Finder or another app to the front join the list in `AGENTS.md`.

## Testing Decisions

- **Good tests check what a caller sees.** They run a request or an operation and check the disk, the pasteboard text, the menu's item list or the command that ran. They do not inspect view internals.
- **Disk changes** are tested against real temporary folders, with no mocks, in the KelpieStore tests. Trash is tested with a temporary file and the returned Trash URL is removed after the check.
- **Naming rules and requests** are tested in the KelpieCore tests, modelled on the existing file tree and request tests.
- **The menu** is tested as data in the KelpieUI tests, modelled on the file outline tests: which items a file, a folder and the empty area get, in which order, and which command and arguments each one runs.
- **Inline rename** is tested through the outline's coordinator: committing a name runs exactly one `files.rename`, and cancelling runs none.
- **Finder, external editors and the browser tab** are checked by hand, because they bring another app to the front or need the running app.
- **Final run.** The test targets of the changed modules and `make lint`. `make smoke` is not needed.

## Out of Scope

- Paste, drag and drop, and multiple selection.
- Watching the disk for changes.
- Retargeting or closing the tabs of a renamed or trashed file.
- Undo of file changes.
