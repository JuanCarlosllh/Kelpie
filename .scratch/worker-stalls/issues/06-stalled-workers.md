# 06: Stalled workers

**What to build:** Kelpie marks a worker stalled when its turn ended and the orchestrator has not moved it on for five minutes, counted only while the orchestrator's agent is not running. A message, step, approval, answer, stop or remove clears it. Kelpie raises `stalled terminal=N` once per stalled turn, and the row shows in Needs You.

**Blocked by:** 01

**Status:** open

- [ ] A KelpieCore type decides stalls from the turn's end, the orchestrator's actions and its state, with tests.
- [ ] `worker.list` and `worker.show` report `stalled`.
- [ ] The stalled event goes through the wait once per turn.
- [ ] Needs You holds stalled workers, and the row says why.
- [ ] `orchestrator.md` and the event table describe it.
