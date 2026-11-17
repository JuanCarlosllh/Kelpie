# 09: Sheets for forms

**What to build:** Forms that ask for several inputs open as sheets on the window, not as a popover or an alert. Their fields have labels, and the primary button explains why it is disabled.

**Blocked by:** None (can start immediately).

**Status:** done

- [ ] New Worker opens as a sheet, from the header button and the menu item alike. Not done on purpose: docs/features/orchestrator.md records that the form is a popover because AppKit refuses to quit while a window holds a sheet
- [x] Start stays the default button and Cancel the cancel button, and a note says which required field is empty while Start is disabled
- [x] New Worktree is already a sheet on the window. Its field now has a visible label, "Name or issue"
- [x] Both forms keep their current validation and failure messages
- [x] docs/features/orchestrator.md describes the missing note
