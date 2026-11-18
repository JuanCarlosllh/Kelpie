# 06: An Orchestrator menu

**What to build:** An Orchestrator menu offers the orchestrator's actions with shortcuts, so none lives only in the header or a worker row. Escape interrupts from the conversation, as the Interrupt tooltip already promises.

**Blocked by:** 04, so new shortcuts settle against the final scheme.

**Status:** done

- [x] The menu holds Interrupt, Show Conversation, Show Terminal, New Worker…, New Orchestrator Session…, and Grant, Refuse and Nudge Orchestrator for the selected worker
- [x] Interrupt answers Command-period, and Escape in the conversation's input. Changed: Command-period acts only in the orchestrator's space, so it never stops the orchestrator from a worker's terminal
- [x] New Worker… has a shortcut, and Show Conversation and Show Terminal have shortcuts
- [x] Grant, Refuse and Nudge are disabled when the selected worker has no approval or is not stalled
- [x] The worker row's context menu gains Show Worktree, which today only Command-click reaches
- [x] docs/features/orchestrator.md lists the menu and its shortcuts
