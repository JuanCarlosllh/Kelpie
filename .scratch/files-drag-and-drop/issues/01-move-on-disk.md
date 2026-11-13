# 01: Move on disk

**What to build:** the disk port gains a move of several entries into one folder, with no UI and no command. See "The disk port gains a move" in the spec.

**Blocked by:** none

**Status:** ready-for-agent

- [ ] `FileChanging` has a method that moves several paths into one folder and returns their new paths, in the same order.
- [ ] It checks every name in the target before moving anything, and refuses the whole move with a clear error naming the first clash.
- [ ] A missing entry is refused before anything moves.
- [ ] A failure part way stops and reports which entries already moved.
- [ ] `DiskFiles` implements it with `FileManager` and is tested against real temporary folders: one file, several entries, a folder with contents, a clash, a missing entry.
- [ ] The feature doc names the move in its sentence on `DiskFiles`.
