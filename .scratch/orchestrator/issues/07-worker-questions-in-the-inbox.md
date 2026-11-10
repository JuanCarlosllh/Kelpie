# 07: Worker questions in the inbox

**What to build:** when a worker asks a question, the hook holds it through the worker's session host, and the question appears in the inbox in the orchestrator section, where the user answers it in place. This slice covers workers only, so agents the user drives by hand behave as today. See the Inbox section of the spec and ADR 0002.

**Blocked by:** 01, 03

**Status:** wontfix

Superseded by ADR 0004: main's Control Panel answers waiting agents by typing through the session host, so there are no waiting hooks.

- [ ] A worker's question shows in the inbox with its questions and options, and `state` reports it.
- [ ] An answer given in the inbox reaches the worker, which continues without a prompt in its terminal.
- [ ] "Answer in terminal" releases the hook, so the normal prompt appears in the terminal.
- [ ] A question with no answer after ten minutes is released to the terminal.
- [ ] A pending question survives a Kelpie quit and relaunch and shows again in the inbox.
- [ ] A question from an agent that is not a worker is not held.
- [ ] The feature doc describes the inbox.
