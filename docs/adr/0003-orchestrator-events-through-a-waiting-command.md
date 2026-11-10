# The orchestrator receives events through a waiting command

The orchestrator keeps one Kelpie command running in the background, which exits with one line when the next worker event happens. Claude Code wakes a session when its background command ends, so an idle orchestrator spends no tokens and nothing is typed into its terminal. This relies only on documented behavior.

## Considered Options

- **Typing a wake-up line into the orchestrator's terminal, as Orca does.** Rejected. Orca's users report that it collides with what they are typing.
- **Claude Code's messaging socket between sessions.** Rejected for now. Its message format is not documented and has no stability promise.
- **The orchestrator polls worker status.** Rejected. Every poll costs tokens.
