# 05: Consent rules in the skill

**What to build:** the `kelpie` skill and system prompt tell the orchestrator to say in each start brief when to open a draft pull request, to raise an approval for whatever needs consent, never a question in the conversation, and to park a worker on purpose with a step such as "awaiting merge".

**Blocked by:** 06

**Status:** done

- [x] The start section says the brief decides when to open a draft pull request.
- [x] The `turn-finished` row says to answer from the brief or raise an approval.
- [x] The skill describes parking with a step, and the `stalled` event.
- [x] The example workflow in `orchestrator.md` follows the rules.
