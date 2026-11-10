# 13: Approvals

**What to build:** the orchestrator asks the user for an approval before a worker moves on, for example after a plan. The approval shows on the worker's row in the orchestrator's dashboard. Only the user can grant or refuse it, and the orchestrator learns the decision when it wakes. See "Workflows and approvals" in the spec.

**Blocked by:** 05, 06

**Status:** ready-for-agent

- [ ] An approve command raises an approval for an owned worker with a summary.
- [ ] The worker's row shows the approval with Grant and Refuse, and an optional note.
- [ ] Pending approvals count in the waiting badge when ticket 10 has landed.
- [ ] Wait exits with an event that carries the decision and the note.
- [ ] The orchestrator cannot grant or refuse an approval.
- [ ] A pending approval survives a Kelpie quit and relaunch.
- [ ] The commands skill and the feature doc describe approvals.
