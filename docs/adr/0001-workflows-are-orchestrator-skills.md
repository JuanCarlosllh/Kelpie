# Workflows are orchestrator skills

A workflow is a skill that the user writes for the orchestrator, not a format that the app parses and runs. Teams already describe their processes in prose, such as kit's plan, stories, work and review, and moving between steps takes judgment that a fixed state machine cannot make. The app therefore knows only the step name that the orchestrator reports for each worker, and it enforces no order. An approval is a request that the orchestrator raises, so a workflow that skips one is a bug in its skill, not something the app prevents.

## Considered Options

- **A step list in the app, with gates it enforces.** Rejected. It needs a format of our own and cannot express "go back to work when the review finds problems".
- **Step lists and gates in the skill's header, read by the app.** Rejected. It brings the format back, and Claude Code may not accept extra header fields.
