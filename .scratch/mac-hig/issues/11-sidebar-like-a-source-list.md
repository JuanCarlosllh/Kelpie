# 11: The sidebar behaves like a source list

**What to build:** The hand-built sidebar keeps its animated rows but behaves like a Mac source list. Typing selects, folding is visible, and a click on a row always selects it.

**Blocked by:** 01, which changes the same rows' pointer and hover modifiers.

**Status:** done

- [x] With the sidebar focused, typing letters selects the next row whose title starts with them
- [ ] Rows that fold show a disclosure chevron on the leading edge at all times, not only on hover at the trailing edge. Not done on purpose: the project header acts as a section header, and Finder's sidebar shows its section chevron on hover at the trailing edge too. Left and Right fold from the keyboard
- [x] Rows no longer draw a hover fill, and selection keeps the system selection colour
- [x] Clicking a project's folder icon selects the row, and its colour moves to the row's context menu
- [x] docs/features/sidebar.md matches
