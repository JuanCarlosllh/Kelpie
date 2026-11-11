---
status: superseded by ADR-0004
---

# The inbox answers prompts through waiting hooks

Kelpie's plugin catches every question, permission prompt and MCP question with a hook that stays open until the inbox answers it. The hook holds its connection to the session host, not to the app, so a pending prompt survives a quit and a relaunch of Kelpie. The hook releases the prompt to the terminal when the user chooses "Answer in terminal", when the agent's terminal is on screen in the active window, or after ten minutes. Hooks are the only documented way for another program to answer Claude Code's prompts.

## Considered Options

- **Typing the answer into the terminal.** Rejected. It depends on the layout of the prompt and collides with the user's typing.
- **Claude Code's MCP permission relay.** Rejected. It is a research preview, works only with a claude.ai login, and does not cover questions.

## Consequences

Whether the terminal prompt stays hidden while a hook waits is not documented. The first slice of the orchestrator work checks it before any inbox code.

Ticket 01 checked it on Claude Code 2.1.322. The design holds for questions and MCP questions only.

- A PreToolUse hook on AskUserQuestion and an Elicitation hook hide the prompt while they wait. Exiting with no output releases it. Returning an answer skips it.
- A PermissionRequest hook does not hide the dialog. The terminal and the hook race, and the first answer wins.
- After a terminal answer, Claude Code does not kill the PermissionRequest hook. The inbox needs another signal to drop the item.
- The hook cannot release a permission prompt, because it is already on screen. "Answer in terminal" only matters for questions and MCP questions.
- Keys typed while a question is hidden land in the chat input box. Releasing the prompt as soon as the terminal is on screen keeps that window short.
