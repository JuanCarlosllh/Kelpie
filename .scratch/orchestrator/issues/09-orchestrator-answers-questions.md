# 09: The orchestrator answers questions

**What to build:** a worker's question reaches the user on the Control Panel and wakes the orchestrator at the same time. The orchestrator may answer question choices of its own workers through the same answer path as the Control Panel cards. Permission prompts stay with the user. See "Answering waiting agents" in the spec and ADR 0004.

**Blocked by:** 04, 05

**Status:** done

- [x] Wait exits with a question event when an owned worker starts waiting on a question.
- [x] A questions command lists the waiting questions of owned workers with their choices.
- [x] An answer command answers a question choice of an owned worker through the Control Panel's answer path.
- [x] Answer fails for permission choices, prompts without choices, and agents that are not owned workers.
- [x] A late answer, after the user already answered, fails with a clear error and types nothing.
- [x] The commands skill and the feature doc describe questions and answer.
