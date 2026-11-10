# 12: Start form

**What to build:** the user starts a worker from a form in the orchestrator section, picking a project, a name or issue, a workflow and a prompt. The form uses the same start command as the orchestrator, then hands the worker to the orchestrator. See the Workflows and approvals section of the spec.

**Blocked by:** 05, 11

**Status:** ready-for-agent

- [ ] The form lists projects and workflows and starts a worker through the start command.
- [ ] The new worker belongs to the orchestrator, and wait exits with a handover event that names its workflow.
- [ ] Without a running orchestrator, the form offers only workers with no workflow.
- [ ] Errors from start, such as the cap, show in the form.
- [ ] The feature doc describes the form.
