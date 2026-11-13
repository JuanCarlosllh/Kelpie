# 03: Multiple selection

**What to build:** the Files outline selects several rows with the usual Mac keys, and `state` reports the selection. See "The outline allows multiple selection" and "State" in the spec.

**Blocked by:** none

**Status:** ready-for-agent

- [ ] ⌘-click adds or removes a row, ⇧-click selects a range, ⇧↑ and ⇧↓ extend, and ⌘A selects every shown row while the list has the focus.
- [ ] A ⌘-click or ⇧-click only changes the selection. It never opens a file or toggles a folder.
- [ ] A plain click still selects one row and opens a file or toggles a folder, as today.
- [ ] Return opens every selected file and ignores folders. With one row it behaves as today.
- [ ] A reload keeps every selected row that still exists.
- [ ] The rename of the row menu still works, and F2 starts it only with one row selected.
- [ ] `filesPanel.selected` lists the selected rows as relative paths in outline order, in the form of `rows`.
- [ ] The feature doc describes the keys and the `selected` field.
