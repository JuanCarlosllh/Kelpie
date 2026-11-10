# 13: Approvals

**What to build:** the orchestrator asks the user for an approval before a worker moves on, for example after a plan. The approval appears in the inbox, only the user can grant or refuse it, and the orchestrator learns the decision when it wakes. See the Workflows and approvals section of the spec.

**Blocked by:** 05, 07

**Status:** ready-for-agent

- [ ] An approve command raises an approval for an owned worker with a summary, and it shows in the inbox with a link to the worker.
- [ ] The user can grant or refuse it, with an optional note.
- [ ] Wait exits with an event that carries the decision and the note.
- [ ] The orchestrator cannot answer an approval.
- [ ] A pending approval survives a Kelpie quit and relaunch.
- [ ] The commands skill and the feature doc describe approvals.
