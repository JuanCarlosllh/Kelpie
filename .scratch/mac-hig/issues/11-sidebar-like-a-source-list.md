# 11: The sidebar behaves like a source list

**What to build:** The hand-built sidebar keeps its animated rows but behaves like a Mac source list. Typing selects, folding is visible, and a click on a row always selects it.

**Blocked by:** 01, which changes the same rows' pointer and hover modifiers.

**Status:** ready-for-agent

- [ ] With the sidebar focused, typing letters selects the next row whose title starts with them
- [ ] Rows that fold show a disclosure chevron on the leading edge at all times, not only on hover at the trailing edge
- [ ] Rows no longer draw a hover fill, and selection keeps the system selection colour
- [ ] Clicking a project's folder icon selects the row, and its colour moves to the row's context menu
- [ ] docs/features/sidebar.md matches
