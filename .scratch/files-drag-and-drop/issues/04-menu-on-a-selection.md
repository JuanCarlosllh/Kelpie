# 04: The row menu on a selection

**What to build:** the row menu and its shortcuts act on every selected row, and the multi-entry commands accept several paths. See "The menu takes a list of rows", "Shortcuts follow the menu" and "Lists of paths travel one per line" in the spec.

**Blocked by:** 02, 03

**Status:** ready-for-agent

- [ ] The pure menu function takes a list of rows. One row gives today's menu. Several give only Copy, Copy Path, Copy Relative Path, Duplicate, Reveal in Finder and Move to Trash, in today's group order.
- [ ] A right click on a selected row targets the selection. A right click on another row targets that row alone. A menu opened without a click targets the selection.
- [ ] `files.copy`, `files.copyPath`, `files.duplicate`, `files.trash` and `files.showInFinder` accept `paths` through ticket 02's helper. Both `path` and `paths` together are refused, and a single `path` keeps working.
- [ ] Copy puts every file URL on the pasteboard. Copy Path and Copy Relative Path copy one path per line. Duplicate and Move to Trash act on each entry and reread once. Reveal in Finder selects them all in one window.
- [ ] Each menu item on a selection runs its command once, with every path.
- [ ] ⌘⌥C, ⌘⌥⇧C and ⌘⌫ act on the selection. F2 acts only with one row selected.
- [ ] The feature doc describes the menu on a selection and the `paths` argument of each command.
