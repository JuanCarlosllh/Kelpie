# 05: Wait for events

**What to build:** the orchestrator keeps one waiting command running in the background, and Claude Code wakes it when that command exits with the next worker event. The control socket learns to keep a request open far past today's few-second reply deadline. See the Events section of the spec and ADR 0003.

**Blocked by:** 03

**Status:** ready-for-agent

- [ ] The control socket and the command-line tool support a request that stays open until an event or until the caller ends it, without breaking the deadline of normal requests.
- [ ] Wait exits with one line when an owned worker finishes a turn or ends.
- [ ] Events that happen while no wait is running are queued and returned by the next wait, in order.
- [ ] An orchestrator that starts a worker and runs wait in the background wakes when the worker is done, without polling.
- [ ] The commands skill tells the orchestrator to keep one wait running, and the feature doc describes it.
