# 02: Orchestrator entry and session

**What to build:** a fixed Orchestrator row at the top of the sidebar, next to the Control Panel row, as a space of its own. The first time the user opens it, Kelpie starts the orchestrator: Claude Code in its own folder outside every project, with an orchestrator-only plugin that carries the system prompt and the commands skill. After that, the orchestrator resumes on every relaunch like other agents. See the Orchestrator section of the spec.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] The entry is a space of its own, selectable from the sidebar, the socket and history, and `state` reports it.
- [ ] Opening the entry for the first time starts the orchestrator. Opening it again shows the same session.
- [ ] The system prompt is appended at launch, so it survives resume, and Claude Code's file-editing tools are disabled.
- [ ] The orchestrator folder's Claude Code settings allow the Kelpie command-line tool without a prompt and allow the orchestrator socket in the sandbox.
- [ ] The orchestrator plugin loads only into the orchestrator's terminal. Other terminals keep only Kelpie's hook plugin.
- [ ] After a quit and relaunch, the orchestrator resumes its conversation.
- [ ] The orchestrator feature doc exists and the features table in AGENTS.md lists it.
