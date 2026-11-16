# 10: Conversation view

**What to build:** the middle of the orchestrator's space shows the conversation, drawn from the orchestrator's transcript file, with a switch to the real terminal, as `docs/adr/0006` decides. This ticket only reads. Tickets 11 and 12 add input and answers.

**Blocked by:** 01

**Status:** done

- [x] The view shows the user's messages and the orchestrator's text replies, in order.
- [x] Tool calls other than `kelpie` that run between two replies collapse into one line, such as "Used 3 tools · Jira", that expands to one line per call.
- [x] `kelpie` calls and the wake-ups of `kelpie wait` do not show, because ticket 08 records them.
- [x] A worker's issue key or terminal named in a reply becomes a chip that selects the worker.
- [x] The view follows the transcript as it grows, and finds the new file after New Session.
- [x] A Conversation and Terminal switch sits in the header band, and Terminal shows the orchestrator's terminal as today.
- [x] A transcript Kelpie cannot read shows a message and the Terminal switch.
- [x] The transcript reader shares the code of `ClaudeTranscripts`.
- [x] `orchestrator.md` describes the view and its gotchas.
