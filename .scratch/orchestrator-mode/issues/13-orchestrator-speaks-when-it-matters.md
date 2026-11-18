# 13: The orchestrator speaks only when it matters

**What to build:** the orchestrator's system prompt and `kelpie` skill tell it to write to the user only when it needs them or finishes something they asked for, and to handle routine worker events silently, because Kelpie records them as activity.

**Blocked by:** 08, 10

**Status:** done

- [x] The system prompt says what deserves a message: a question for the user, an approval it raised, an opened pull request, a finished task, and a failure it cannot handle.
- [x] It says that step changes, sent commands and answered questions need no message.
- [x] The skill stays below its size limit.
- [ ] A run with a worker through a workflow shows only those messages in the conversation.
- [x] `orchestrator.md` describes the rule.

## Comments

The run of a real orchestrator through a workflow was not checked. It needs a Claude Code login and live workers, so the user checks it on the first real task.
