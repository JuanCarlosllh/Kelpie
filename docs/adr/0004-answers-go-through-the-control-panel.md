# Answers go through the Control Panel

Supersedes ADR 0002. The user, and the orchestrator for its workers, answer waiting agents with the Control Panel's typed answers: the session host types the option's digit only while the agent still waits on that same prompt. Main shipped this before the orchestrator work started, and ticket 01 showed that a waiting hook cannot hide a permission prompt, so hooks would have covered only questions and MCP forms. Prompts with several questions, multiple choice, a typed reason or an MCP form stay in the terminal.

## Consequences

- There is no separate inbox. The Control Panel's Needs You column is where the user answers.
- The orchestrator answers only question choices of its own workers, never permission choices.
- Ticket 01's findings remain the reference if hooks are reconsidered for the prompts the Control Panel cannot answer.
