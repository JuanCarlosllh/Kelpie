# 01: Last message from the Stop hook

**What to build:** a worker's last message is the `last_assistant_message` of its Stop hook, carried with the done report, so the orchestrator never reads a progress line from before the final reply. The transcript stays the fallback when the hook gives none, such as after a relaunch.

**Blocked by:** none

**Status:** done

- [x] `ClaudeCode` reads `last_assistant_message` from a Stop hook and carries it with the done change.
- [x] The status of a done agent holds that message until its next turn starts.
- [x] `noteWorkerTurn` saves it, and reads the transcript only without one.
- [x] Branched from `main` on its own, then brought into this branch.
- [x] `orchestrator.md` describes where the message comes from.
