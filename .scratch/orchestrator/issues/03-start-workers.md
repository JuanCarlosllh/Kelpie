# 03: Start workers from the orchestrator

**What to build:** the orchestrator asks Kelpie for a worker and gets one: a new worktree from a name or a Jira issue, with Claude Code started there on the given prompt. The orchestrator lists the workers it owns. Only the orchestrator's terminal can reach these commands, through its own socket. See the Workers and Commands sections of the spec.

**Blocked by:** 02

**Status:** ready-for-agent

- [ ] The orchestrator's terminal gets its own socket, which answers orchestration commands only. Every other terminal still gets blanked socket variables.
- [ ] Start takes a project and a name or issue, a prompt, and an optional model and permission mode. The prompt is the starting prompt of Claude Code, not typed text.
- [ ] Start refuses any flag that skips permissions, and fails with a clear error past the worker cap, a setting that defaults to 4.
- [ ] List returns the owned workers with their project, worktree, branch and agent state.
- [ ] Ownership survives a quit and relaunch.
- [ ] Workers belong to the orchestrator role: "New Orchestrator Session" starts a fresh conversation, and the new conversation lists the same workers.
- [ ] Start and list are registry commands, so the socket, menus and tests share one path.
- [ ] The commands skill and the feature doc describe start, list and the cap.
