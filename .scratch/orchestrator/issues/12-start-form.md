# 12: Start form

**What to build:** the user starts a worker from a form in the orchestrator section, picking a project, a name or issue, a workflow and a prompt. The form uses the same start command as the orchestrator, then hands the worker to the orchestrator. See the Workflows and approvals section of the spec.

**Blocked by:** 05, 11

**Status:** done

- [x] The form lists projects and workflows and starts a worker through the start command.
- [x] The new worker belongs to the orchestrator, and wait exits with a handover event that names its workflow.
- [x] Without a running orchestrator, the form offers only workers with no workflow.
- [x] Errors from start, such as the cap, show in the form.
- [x] The feature doc describes the form.
