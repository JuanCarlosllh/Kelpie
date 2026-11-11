# 08: Inbox for every agent

**What to build:** the inbox covers permission prompts and MCP questions as well as questions, for every agent in Kelpie. A prompt goes to the terminal instead when the user is looking at that terminal. See the Inbox section of the spec.

**Blocked by:** 07

**Status:** wontfix

Superseded by ADR 0004: main's Control Panel answers waiting agents by typing through the session host, so there are no waiting hooks.

- [ ] Permission prompts show the tool and its input, and the user can allow or deny them in the inbox.
- [ ] MCP questions show their message and fields, and the user can accept, decline or cancel them.
- [ ] Every agent's questions and prompts go to the inbox, not only workers'.
- [ ] A prompt from an agent whose terminal is on screen in the active window is released to the terminal at once.
- [ ] Opening the terminal of an agent with a pending item releases the item to the terminal.
- [ ] The feature doc describes the release rules.
