# 04: Read and steer workers

**What to build:** the orchestrator reads what a worker did and steers it. When a worker's agent finishes, Kelpie saves its last message from the transcript. The orchestrator can send it follow-up text, interrupt it, or stop it. See the Workers section of the spec.

**Blocked by:** 03

**Status:** ready-for-agent

- [ ] Show returns a worker's state, the time in that state, and its last message from the most recent finished turn.
- [ ] Send delivers text only to an idle or done worker. A running worker returns an error that names its state.
- [ ] Interrupt stops the current turn and leaves the agent idle.
- [ ] Stop ends the agent, keeps its terminal and worktree, and removes the worker from the orchestrator's list.
- [ ] The orchestrator can act only on its own workers. Other agents return an error.
- [ ] The commands skill and the feature doc describe show, send, interrupt and stop.
