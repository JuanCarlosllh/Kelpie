# 13: Approvals

**What to build:** the orchestrator asks the user for an approval before a worker moves on, for example after a plan. The approval shows on the worker's row in the orchestrator's dashboard. Only the user can grant or refuse it, and the orchestrator learns the decision when it wakes. See "Workflows and approvals" in the spec.

**Blocked by:** 05, 06

**Status:** done

- [x] An approve command raises an approval for an owned worker with a summary.
- [x] The worker's row shows the approval with Grant and Refuse, and an optional note.
- [x] Pending approvals count in the waiting badge when ticket 10 has landed: `state` and `pendingApprovals` on `WorkspaceModel` expose the count for it.
- [x] Wait exits with an event that carries the decision and the note.
- [x] The orchestrator cannot grant or refuse an approval.
- [x] A pending approval survives a Kelpie quit and relaunch.
- [x] The commands skill and the feature doc describe approvals.
