# 07: Rename in place

**What to build:** the row menu gains Rename, which edits the name of the row in place. Committing runs `files.rename path=P name=NAME`. F2 starts a rename on the selected row. See "Inline naming" and "Return keeps opening" in the spec.

**Blocked by:** 01, 02

**Status:** ready-for-agent

- [ ] `files.rename path=P name=NAME` renames through the port of ticket 01 and answers with the new path.
- [ ] The command refuses the root, a path outside the root, a missing path and the names that ticket 01 refuses.
- [ ] Rename in the menu and F2 put the row's name in edit mode, with the name without its extension selected.
- [ ] Return commits with exactly one `files.rename`. Escape, or an unchanged name, runs none.
- [ ] A refused name shows its message to the user and leaves the file as it was.
- [ ] Return on a row that is not being edited still opens it.
- [ ] After a rename the list shows the new name and keeps the row selected.
- [ ] The feature doc describes the command and the keys.
