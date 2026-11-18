# 07: Nudge button

**What to build:** a stalled row has a Nudge button that sends the orchestrator a message through the conversation input, naming the worker and how long it has stalled. The message shows as the user's and queues while the orchestrator runs.

**Blocked by:** 06

**Status:** done

- [x] Nudge runs `orchestrator.send`, a registry command that the orchestrator's socket refuses.
- [x] It sends through the same path as the conversation input.
- [x] VoiceOver offers it as an action.
- [x] `orchestrator.md` describes it.
