# 08: Activity record

**What to build:** Kelpie records activity for each worker and for the orchestrator as a whole, from what passes through its sockets, and keeps it across a relaunch.

**Blocked by:** none

**Status:** done

- [x] Each orchestration command that changes a worker adds an entry to its activity: start, step, send, interrupt, stop, approve and answer.
- [x] Each worker event adds an entry: turn finished, question, approval decision, merged, ended and handover.
- [x] A pull request that opens adds an entry.
- [x] Clone requests and decisions, handovers without a worker yet, and `restarted` go to the orchestrator's activity.
- [x] Each entry has a time, an actor of you, orchestrator, worker or Kelpie, a line and an optional detail.
- [x] A worker's activity lives in its record and leaves with it.
- [x] The orchestrator's activity has its own file next to the workers file.
- [x] Each keeps its newest 200 entries.
- [x] A command answers the activity of a worker or of the orchestrator, off the orchestrator's socket.
- [x] No prompt or question text of an agent beyond what `worker.questions` already exposes enters the record.
- [x] `orchestrator.md` describes the record and the command.
