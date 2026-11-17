# 02: A wait at every turn end

**What to build:** Kelpie's settings for the orchestrator add a Stop hook that refuses to end a turn while no `kelpie wait` runs, and a session-start hook that reminds it on startup, resume and compaction.

**Blocked by:** none

**Status:** open

- [ ] Kelpie can answer whether a wait runs, allowing a moment for one that is starting.
- [ ] The Stop hook blocks with a reason that tells the orchestrator to start a wait in the background, and lets the turn end when `stop_hook_active` is true.
- [ ] The reason counts queued events when there are any, and leaves them in the queue.
- [ ] The session-start hook fires on startup, resume and compaction.
- [ ] `orchestrator.md` describes both hooks.
