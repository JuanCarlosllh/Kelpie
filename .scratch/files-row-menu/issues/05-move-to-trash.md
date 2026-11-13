# 05: Move to Trash

**What to build:** the row menu gains Move to Trash, styled as the destructive item, backed by `files.trash path=P` and ⌘⌫ on the selected row. The list shows the result at once. See "The list reloads after each change" in the spec.

**Blocked by:** 01, 02

**Status:** ready-for-agent

- [ ] `files.trash path=P` moves the entry to the Trash through the port of ticket 01.
- [ ] The command refuses the root, a path outside the root and a missing path.
- [ ] After it runs, the folder that held the entry is read again, and the listing too while a filter is on.
- [ ] ⌘⌫ trashes the selected row while the file list has the focus, and the menu shows the shortcut.
- [ ] The feature doc describes the command.
