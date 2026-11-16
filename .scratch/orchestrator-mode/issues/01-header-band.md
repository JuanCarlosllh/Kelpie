# 01: Orchestrator header band

**What to build:** the orchestrator's space gets an indigo header band that makes the mode obvious. It replaces the dashboard's own header, so the summary and the placement menu move into it.

**Blocked by:** none

**Status:** ready-for-agent

- [ ] The band shows the orchestrator's agent state: idle, running or waiting.
- [ ] It shows the owned workers against `orchestrator.max-workers`, as text and as one slot per allowed worker.
- [ ] It shows how many workers need the user, in orange, and hides the count at zero.
- [ ] It holds the placement menu, Workflows, New Session and New Worker, which run the existing commands.
- [ ] The dashboard no longer has a header of its own.
- [ ] Indigo is one named colour that tickets 02, 05 and 06 reuse.
- [ ] `orchestrator.md` describes the band.
