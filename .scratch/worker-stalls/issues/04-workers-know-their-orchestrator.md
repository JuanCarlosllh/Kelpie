# 04: Workers know their orchestrator

**What to build:** an owned worker starts with an appended system prompt that says an orchestrator follows it, that it never ends a turn asking for permission in prose, and that it asks with options when it must ask.

**Blocked by:** none

**Status:** done

- [x] `worker.start` and `worker.handover` add the prompt file. A resume keeps it.
- [x] The prompt names no Kelpie command.
- [x] `orchestrator.md` describes it.
