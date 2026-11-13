# 05: Drag and drop

**What to build:** rows drag onto folders to move, with spring-loaded folders, through `files.move` and the drop rule of ticket 02. Dragging out of the app only copies. See "Dragging uses the outline's own drag source and drop target", "Spring-loaded folders" and "After a move" in the spec.

**Blocked by:** 02, 03

**Status:** ready-for-agent

- [ ] Dragging a selected row drags the whole selection, and dragging another row drags only that row. The folder of the space never drags.
- [ ] Each row writes its file URL. Inside the app the operation is move. Outside the app only copy is offered.
- [ ] The drop target uses the drop rule: a folder row receives, a file row gives its folder, the empty area gives the root, and any position between rows retargets to the folder that holds it. The receiving folder is highlighted.
- [ ] A refused or no-op drop shows no target and runs nothing. A drop from another app is refused.
- [ ] An accepted drop runs exactly one `files.move` through the registry. A refused name shows its message in the existing alert.
- [ ] Hovering a collapsed folder opens it through the existing expand path.
- [ ] Drops work on the rows of a filter result.
- [ ] The tests drive the coordinator's drag and drop methods with a small stub of AppKit's dragging info protocol.
- [ ] The feature doc describes the drag and drop rules.
