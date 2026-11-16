# 07: Worker preview pane

**What to build:** a click on a worker row shows the worker's real terminal in one preview pane inside the orchestrator's space, while the terminal stays in its worktree's space, as `docs/adr/0005` decides.

**Blocked by:** 04

**Status:** ready-for-agent

- [ ] A click on a row opens the preview, and a click on another row replaces it.
- [ ] Command-click on a row runs `terminal.select` for the worker's terminal, as a click does today.
- [ ] The preview's header names the worker, offers Open Worktree, and closes the pane.
- [ ] The user can type into the previewed terminal.
- [ ] Selecting the worktree's space shows the terminal there, and coming back shows it in the preview again.
- [ ] The preview closes when its worker leaves the list.
- [ ] The layout file keeps the previewed worker, and a relaunch reopens it while the worker exists.
- [ ] `state` reports the previewed terminal on `orchestrator`.
- [ ] `orchestrator.md` describes the preview and its gotchas.
