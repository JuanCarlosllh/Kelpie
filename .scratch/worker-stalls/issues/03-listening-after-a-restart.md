# 03: Listening after a restart

**What to build:** when Kelpie resumes the orchestrator, it passes a short prompt that tells it to start its wait and check its workers, so an idle orchestrator listens right after a relaunch.

**Blocked by:** 02

**Status:** open

- [ ] The resume of the orchestrator carries the prompt. A new session does not need it.
- [ ] The prompt does not show in the conversation as the user's.
- [ ] `orchestrator.md` describes it.
