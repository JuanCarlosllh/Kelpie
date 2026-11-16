# 06: Duplicate

**What to build:** the row menu gains Duplicate, backed by `files.duplicate path=P`, which copies a file or folder next to the original with Finder's naming and shows it in the list at once.

**Blocked by:** 01, 02

**Status:** done

- [x] `files.duplicate path=P` copies the entry through the port of ticket 01 and answers with the new path.
- [x] The command refuses the root, a path outside the root and a missing path.
- [x] After it runs, the folder is read again, and the listing too while a filter is on.
- [x] The menu shows Duplicate on every row, after the copy items.
- [x] The feature doc describes the command.
