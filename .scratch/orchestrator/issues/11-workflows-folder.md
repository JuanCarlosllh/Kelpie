# 11: Workflows folder

**What to build:** users write workflows as skills in a workflows folder that Kelpie creates in the orchestrator's folder. The orchestrator loads them and can list them. See the Workflows and approvals section of the spec and ADR 0001.

**Blocked by:** 02

**Status:** done

- [x] Kelpie creates the workflows folder and loads its skills into the orchestrator only.
- [x] A workflows command lists each workflow's name and description.
- [x] A Settings button opens the folder.
- [x] Kelpie does not parse workflows beyond their name and description.
- [x] The feature doc shows an example workflow that drives slash commands in a worker and asks for an approval after the plan. Kelpie bundles no workflow.
