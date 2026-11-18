# 11: Conversation input

**What to build:** a native input box under the conversation sends the user's messages to the orchestrator by typing them into its terminal, which the user no longer types into.

**Blocked by:** 10

**Status:** done

- [x] Return sends, and Shift-Return adds a line.
- [x] A message sent while the orchestrator runs queues, as Claude Code queues typed text.
- [x] A slash command passes through as typed.
- [x] Interrupt sends Escape and is disabled while the orchestrator is idle.
- [x] Text the user typed into the terminal and did not submit is not lost.
- [x] The draft survives switching to Terminal and back.
- [x] `orchestrator.md` describes the input and when it types into the terminal.
