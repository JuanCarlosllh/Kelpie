# 13: Browser tab zoom, print and find

**What to build:** A browser tab answers the View menu's zoom commands, prints, and finds in the page, like Safari.

**Blocked by:** None (can start immediately).

**Status:** done

- [x] Zoom In on Command-plus, Zoom Out on Command-minus and Actual Size on Command-0 change the page zoom of the active browser tab, and are disabled for other tabs. Changed: they do nothing in other tabs, as Reload does, because a disabled SwiftUI item keeps its key dead
- [x] Print… on Command-P prints the active browser tab
- [ ] Command-F shows a find bar for the page, and Command-G and Command-Shift-G move between matches. Not done: WKWebView on macOS has no public find bar, so it needs a find bar of Kelpie's own over `WKWebView.find`, its own ticket
- [x] Each command is in the command registry, so bin/kelpie can drive it
- [x] docs/features/browser.md lists the commands
