# 13: Browser tab zoom, print and find

**What to build:** A browser tab answers the View menu's zoom commands, prints, and finds in the page, like Safari.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] Zoom In on Command-plus, Zoom Out on Command-minus and Actual Size on Command-0 change the page zoom of the active browser tab, and are disabled for other tabs
- [ ] Print… on Command-P prints the active browser tab
- [ ] Command-F shows a find bar for the page, and Command-G and Command-Shift-G move between matches
- [ ] Each command is in the command registry, so bin/kelpie can drive it
- [ ] docs/features/browser.md lists the commands
