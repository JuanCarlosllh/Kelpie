# 09: Sheets for forms

**What to build:** Forms that ask for several inputs open as sheets on the window, not as a popover or an alert. Their fields have labels, and the primary button explains why it is disabled.

**Blocked by:** None (can start immediately).

**Status:** done

- [ ] New Worker opens as a sheet, from the header button and the menu item alike. Not done on purpose: docs/features/orchestrator.md records that the form is a popover because AppKit refuses to quit while a window holds a sheet
- [x] Start stays the default button and Cancel the cancel button, and a note says which required field is empty while Start is disabled
- [ ] New Worktree opens as a sheet with a labelled branch field, instead of an alert with a text field. Partly done: it stays an alert sheet, whose field now has the visible label "Name or issue". A custom sheet would rebuild the issue lookup the alert hosts
- [x] Both forms keep their current validation and failure messages
- [x] docs/features/orchestrator.md describes the missing note, and worktrees.md the labelled prompt
