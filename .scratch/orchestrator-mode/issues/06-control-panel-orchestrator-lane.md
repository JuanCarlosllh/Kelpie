# 06: Orchestrator lane and approval links on the Control Panel

**What to build:** with swimlanes by project, the orchestrator's card gets its own lane at the top, in indigo, instead of sharing the Scratchpad's. A worker card with a pending approval links to the orchestrator's space, because its idle agent otherwise looks finished.

**Blocked by:** 05

**Status:** ready-for-agent

- [ ] The Orchestrator lane comes first and holds only the orchestrator's card.
- [ ] Workers stay in their project lanes.
- [ ] Without swimlanes the orchestrator's card is tinted indigo.
- [ ] A worker card with a pending approval shows "Plan approval waits for you" and Open Orchestrator, which selects the orchestrator's space.
- [ ] The card does not grant or refuse.
- [ ] `state` reports the lane on the board.
- [ ] `control-panel.md` drops the gotcha about the shared lane.
