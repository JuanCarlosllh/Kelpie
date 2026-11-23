# Any Claude Code tab shows its conversation in its own pane

Extends ADR 0006 beyond the orchestrator. Every terminal tab where Claude Code runs can show its conversation instead of its terminal, inside its own pane, and the orchestrator becomes one user of that view. The tab stays a terminal tab, so its session host, resume, agent status and Control Panel card keep working, and the terminal stays one switch away. Tabs still open on their terminal by default. A new entry opens a tab that runs Claude Code and shows its conversation from the start.

## Considered Options

- **A new kind of tab that owns a hidden terminal.** Rejected. It would need its own resume and agent wiring, and would lose the terminal as the fallback for prompts the view cannot answer.
- **Cover the whole space, as the orchestrator does.** Rejected for other spaces. A split could no longer show a conversation beside a shell. The orchestrator keeps its cover.
- **Build a second view beside the orchestrator's.** Rejected. The two would drift apart. Worker chips, nudges and hiding `kelpie` calls plug into the shared view only in the orchestrator.

## Consequences

- The user can now type into the same session from the conversation and from the terminal. ADR 0006 relied on the user never typing into the terminal. Unsent text in the terminal's input box goes out with the next message.
- Each tab remembers its choice in the layout file. While Claude Code is gone, the tab shows its terminal, and the conversation returns once Claude Code starts there again.
- Claude Code asks before it reads files outside its working folder. Pasted images go to a folder that Kelpie owns, and only tabs opened from the new entry start with that folder added.
- A Claude Code update that changes the transcript format now breaks every conversation tab, not just the orchestrator's. Show Terminal stays the fallback.
