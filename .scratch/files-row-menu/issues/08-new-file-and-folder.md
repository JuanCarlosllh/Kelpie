# 08: New File and New Folder

**What to build:** the row menu gains New File and New Folder at its top, on every row and on the empty area. They run `files.newFile [path=FOLDER]` and `files.newFolder [path=FOLDER]`, then start the in-place rename of ticket 07 on the new row. See "Inline naming" in the spec.

**Blocked by:** 07

**Status:** ready-for-agent

- [ ] `files.newFile` and `files.newFolder` create the entry through the port of ticket 01 and answer with the new path.
- [ ] Without a path they create in the root. A path must be a folder inside the root.
- [ ] From a folder row the entry lands in that folder, which opens. From a file row it lands beside the file. From the empty area it lands in the root.
- [ ] The new row is selected, scrolled into view and in edit mode once the folder is read again.
- [ ] Escape during that first rename keeps the entry with its default name.
- [ ] The menu on the empty area shows exactly these two items.
- [ ] The feature doc describes both commands.
