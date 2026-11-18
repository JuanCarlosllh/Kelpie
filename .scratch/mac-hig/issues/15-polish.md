# 15: Polish

**What to build:** Smaller gaps against the HIG close: a customizable toolbar, a Help menu that leads somewhere, a visible Reset, motion that follows the system and proper empty states.

**Blocked by:** None (can start immediately).

**Status:** done, with two criteria left out

- [ ] The toolbar can be customized. Not done on purpose: the toolbar's tracking separators place the window buttons in the sidebar and Review Branch before the inspector, as docs/features/window.md describes, and a user who removed one would break that layout
- [ ] Help opens Kelpie's documentation. Not done: Kelpie has no published documentation to open, and the Help menu's search already finds every menu command
- [x] The Reset button of a setting shows whenever its value differs from the default, not only on hover
- [x] The usage ring's animation follows Reduce Motion
- [x] The thinking indicator in the conversation stops forcing a layout of the whole window on every frame
- [x] The Extensions settings page and the usage popover's Now tab show content-unavailable views when they have nothing
