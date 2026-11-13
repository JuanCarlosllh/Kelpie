# 04: Open in Browser

**What to build:** the row menu gains Open in Browser on files, which opens the file in a browser tab of Kelpie. `files.openInBrowser path=P` is the only way a tab gets a file URL. See "Open in Browser loads a local file" in the spec, and read `docs/features/browser.md` first.

**Blocked by:** 02

**Status:** ready-for-agent

- [ ] `files.openInBrowser path=P` opens a browser tab in the selected space that shows the file.
- [ ] The page can read the folder of the space and nothing outside it.
- [ ] The command refuses a folder, a path outside the root and a missing path.
- [ ] The address field, `browser.open` and `browser.load` still refuse file URLs.
- [ ] A relaunch restores the tab or drops it cleanly, never a broken tab.
- [ ] The menu shows the item on files only.
- [ ] The files and browser feature docs describe the command.
