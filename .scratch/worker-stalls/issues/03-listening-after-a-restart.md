# 03: Listening after a restart

**What to build:** when Kelpie resumes the orchestrator, it passes a short prompt that tells it to start its wait and check its workers, so an idle orchestrator listens right after a relaunch.

**Blocked by:** 02

**Status:** done

- [x] The resume of the orchestrator carries the prompt. A new session does not need it.
- [x] The prompt does not show in the conversation as the user's.
- [x] `orchestrator.md` describes it.
