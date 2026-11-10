# The inbox answers prompts through waiting hooks

Kelpie's plugin catches every question, permission prompt and MCP question with a hook that stays open until the inbox answers it. The hook holds its connection to the session host, not to the app, so a pending prompt survives a quit and a relaunch of Kelpie. The hook releases the prompt to the terminal when the user chooses "Answer in terminal", when the agent's terminal is on screen in the active window, or after ten minutes. Hooks are the only documented way for another program to answer Claude Code's prompts.

## Considered Options

- **Typing the answer into the terminal.** Rejected. It depends on the layout of the prompt and collides with the user's typing.
- **Claude Code's MCP permission relay.** Rejected. It is a research preview, works only with a claude.ai login, and does not cover questions.

## Consequences

Whether the terminal prompt stays hidden while a hook waits is not documented. The first slice of the orchestrator work checks it before any inbox code.
