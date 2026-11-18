# Worker stalls

Status: ready-for-agent

Terms follow `GLOSSARY.md`, which defines a stalled worker. The orchestrator still wakes through `kelpie wait`, as `docs/adr/0003` decides.

## Problem Statement

Workers stall: a worker ends its turn asking for a go-ahead, such as opening a pull request, and nothing moves it on until the user notices, sometimes for hours. In the debug orchestrator's transcript of November 11 to 17, eight such turns stalled. Five stalled because Kelpie saved an earlier progress line as the worker's last message, so the orchestrator thought the worker was still busy. One stalled because the orchestrator asked the user only in its conversation, and two because no wait was running. Waits lapsed 24 times for over a minute: turns that ended without a new wait, Claude Code restarts, sleep and interrupts.

## Solution

- **True last message.** Kelpie saves the final message that Claude Code hands the worker's Stop hook, and reads the transcript only when the hook gives none.
- **A wait at every turn end.** The orchestrator's Stop hook refuses to end a turn while no wait runs and tells it to start one. Its session-start hook says the same on startup, resume and compaction.
- **Listening after a restart.** Kelpie resumes the orchestrator with a short prompt to start its wait and check its workers.
- **Workers know their orchestrator.** An owned worker gets a system prompt: never end a turn asking for permission in prose, ask with options instead.
- **No consent for a draft pull request.** The start brief says when to open it. Whatever needs consent goes through an approval, never a question in the conversation.
- **Stalled workers.** A worker whose turn ended and that the orchestrator has not moved on for five minutes, counted while the orchestrator is not running, is stalled. A message, step, approval, answer, stop or remove clears it. Kelpie raises one `stalled` event through the wait, and the row shows in Needs You with a Nudge button that sends the orchestrator a message through the conversation.

## Out of scope

- Typing into the orchestrator's terminal, which `docs/adr/0003` rejects.
- Guessing from a last message whether it asks something.
- Excluding workers with an open pull request from stalls. The orchestrator parks them with a step such as "awaiting merge".
