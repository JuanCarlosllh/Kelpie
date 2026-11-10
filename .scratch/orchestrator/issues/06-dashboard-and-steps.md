# 06: Dashboard and step names

**What to build:** the orchestrator section shows a row for each worker, and the orchestrator reports which step of its workflow each worker is in. See the Dashboard section of the spec.

**Blocked by:** 04

**Status:** ready-for-agent

- [ ] A step command records a free-text step name for an owned worker, and `state` reports it.
- [ ] Each row shows project, branch, workflow, step, agent state, time in state, the pull request badge and the first line of the last message.
- [ ] Rows are grouped in this order: needs you, running, done. Needs you means the agent is waiting.
- [ ] A click on a row opens the worker's space.
- [ ] Rows update live as states and steps change.
- [ ] The feature doc describes the dashboard and the step command.
