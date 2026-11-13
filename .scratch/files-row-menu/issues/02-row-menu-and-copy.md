# 02: Row menu with Open and the copy items

**What to build:** a right click on a row of the Files section opens a context menu that targets that row. This ticket ships the menu itself with Open, Copy, Copy Path and Copy Relative Path, the commands behind the copy items, and the two copy shortcuts. See "The menu is data first", "One target per menu" and "Paths are checked" in the spec. The Source Control outline and the worker row menu are the precedents.

**Blocked by:** none

**Status:** ready-for-agent

- [ ] A pure function returns the menu's items for a file row, a folder row and the empty area, and the outline builds its `NSMenu` from it.
- [ ] The menu targets the clicked row, not the selection. The empty area gets no items yet, and the Scratchpad has no menu.
- [ ] Open shows only for files and does what a click does.
- [ ] `files.copy path=P` puts the file URL on the general pasteboard.
- [ ] `files.copyPath path=P [relative=true]` puts the absolute path, or the path relative to the root, on the pasteboard as text.
- [ ] Both commands refuse a path outside the root, a missing path and the Scratchpad.
- [ ] ⌘⌥C and ⌘⌥⇧C act on the selected row while the file list has the focus, and the menu shows them.
- [ ] The menu works on the rows of a filter result.
- [ ] The feature doc describes the menu and the two commands.
