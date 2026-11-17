# 04: Mac-standard history shortcuts

**What to build:** Command-[ and Command-] go back and forward through history, as in every Mac app. Previous Pane and Next Pane move to other keys. Back and Forward dim in the Go menu when there is nowhere to go, without losing their key equivalents.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] Go Back is Command-[ and Go Forward is Command-]
- [ ] Previous Pane and Next Pane get new shortcuts that clash with no system or app shortcut, and the Pane menu shows them
- [ ] Back and Forward are disabled when history allows neither, through AppKit menu validation, and the keys still work once history allows them
- [ ] Command-Shift-T is checked against browsers' "reopen closed tab", and the decision is written in the feature doc
- [ ] docs/features/window.md and terminals.md list the new shortcuts, and the smoke test still passes
