# Orchestrator mode

Status: ready-for-agent

Mockup: https://claude.ai/artifact/WxLJetFKrHevj3W59Prcqe. Terms follow `GLOSSARY.md`. Decisions behind the preview and the conversation view are in `docs/adr/0005` and `docs/adr/0006`.

## Problem Statement

The orchestrator's space looks like any other space, so the user cannot tell at a glance that they are in orchestrator mode. Its terminal mixes the user's conversation with worker events and the orchestrator's reactions to them, which feels unnatural. Workers are named by branch, their Jira issue and pull request hide behind a right-click, and nothing outside the orchestrator's space says which agents are workers. A click on a worker leaves the orchestrator's space.

## Solution

The orchestrator keeps being one global Claude Code session, and its space gets a look and a layout of its own.

- **Mode.** An indigo header band shows the orchestrator's state, the workers against the cap, how many need the user, and New Worker, Workflows, New Session and the placement menu. The sidebar's Orchestrator row shows its state and counts in the same accent.
- **Workers.** A worker is named by its issue, or by its branch without one. Its row carries a Jira chip with the status and a pull request chip with number, state and checks. Workers carry an indigo mark and their step in the sidebar and on the Control Panel. The worker list is a left column by default.
- **Preview.** A click on a worker shows its real terminal in one preview pane inside the orchestrator's space, as `docs/adr/0005` decides. Command-click still goes to the worktree.
- **Conversation and activity.** Kelpie draws the conversation as a native view over the orchestrator's terminal, as `docs/adr/0006` decides. Activity is recorded per worker and for the orchestrator as a whole, and shows in the preview pane. The orchestrator speaks in the conversation only when it needs the user or finishes something the user asked for.
- **Control Panel.** The orchestrator gets its own lane at the top. A worker card with a pending approval links to the orchestrator's space.

## Out of scope

- Several orchestrators.
- Driving Claude Code over stream-json or through the Agent SDK.
- Remembering a worker's past pull requests. The chip shows the pull request of the current branch.
- Granting approvals anywhere but the orchestrator's space.
