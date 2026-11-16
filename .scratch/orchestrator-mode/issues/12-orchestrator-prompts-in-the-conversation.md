# 12: Orchestrator questions and permission prompts in the conversation

**What to build:** when the orchestrator waits on a question or a permission prompt, the conversation shows it with answer buttons that take the Control Panel's answer path.

**Blocked by:** 10

**Status:** ready-for-agent

- [ ] A single question with choices shows its text and one button per option.
- [ ] A permission prompt shows Allow, Always Allow and Deny.
- [ ] A button runs `agent.answer` for the orchestrator's terminal.
- [ ] A prompt the Control Panel cannot answer shows Open Terminal, which flips the switch to Terminal.
- [ ] The card leaves once the orchestrator no longer waits, however it was answered.
- [ ] `orchestrator.md` describes the cards.
