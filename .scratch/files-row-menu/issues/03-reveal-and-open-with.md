# 03: Reveal in Finder and Open With for a row

**What to build:** the row menu gains Reveal in Finder and an Open With submenu of the installed editors. `files.showInFinder` and `files.openWith` gain an optional `path`, checked against the root, and keep their behaviour without it. See the Commands decision in the spec.

**Blocked by:** 02

**Status:** ready-for-agent

- [ ] `files.showInFinder path=P` selects that entry in Finder, and without a path still shows the folder of the space.
- [ ] `files.openWith app=ID path=P` opens that file or folder in the editor, and without a path still opens the folder of the space.
- [ ] Both refuse a path outside the root or a missing path.
- [ ] The menu shows both items on every row, and Open With lists the installed editors, or is left out when none is installed.
- [ ] The feature doc describes the new argument.
