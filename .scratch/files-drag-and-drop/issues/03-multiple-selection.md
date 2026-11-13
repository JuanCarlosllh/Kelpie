# 03: Multiple selection

**What to build:** the Files outline selects several rows with the usual Mac keys, and `state` reports the selection. See "The outline allows multiple selection" and "State" in the spec.

**Blocked by:** none

**Status:** done

- [x] ⌘-click adds or removes a row, ⇧-click selects a range, ⇧↑ and ⇧↓ extend, and ⌘A selects every shown row while the list has the focus.
- [x] A ⌘-click or ⇧-click only changes the selection. It never opens a file or toggles a folder.
- [x] A plain click still selects one row and opens a file or toggles a folder, as today.
- [x] Return opens every selected file and ignores folders. With one row it behaves as today.
- [x] A reload keeps every selected row that still exists.
- [x] The rename of the row menu still works, and F2 starts it only with one row selected.
- [x] `filesPanel.selected` lists the selected rows as relative paths in outline order, in the form of `rows`.
- [x] The feature doc describes the keys and the `selected` field.
