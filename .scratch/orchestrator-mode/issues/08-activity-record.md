# 08: Activity record

**What to build:** Kelpie records activity for each worker and for the orchestrator as a whole, from what passes through its sockets, and keeps it across a relaunch.

**Blocked by:** none

**Status:** ready-for-agent

- [ ] Each orchestration command that changes a worker adds an entry to its activity: start, step, send, interrupt, stop, approve and answer.
- [ ] Each worker event adds an entry: turn finished, question, approval decision, merged, ended and handover.
- [ ] A pull request that opens adds an entry.
- [ ] Clone requests and decisions, handovers without a worker yet, and `restarted` go to the orchestrator's activity.
- [ ] Each entry has a time, an actor of you, orchestrator, worker or Kelpie, a line and an optional detail.
- [ ] A worker's activity lives in its record and leaves with it.
- [ ] The orchestrator's activity has its own file next to the workers file.
- [ ] Each keeps its newest 200 entries.
- [ ] A command answers the activity of a worker or of the orchestrator, off the orchestrator's socket.
- [ ] No prompt or question text of an agent beyond what `worker.questions` already exposes enters the record.
- [ ] `orchestrator.md` describes the record and the command.
