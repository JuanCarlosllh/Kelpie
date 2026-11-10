# 01: Hook visibility test

**What to build:** a recorded answer to whether Claude Code hides the terminal prompt while a hook that answers it is still running. The inbox design in ADR 0002 depends on it. Use a throwaway plugin whose hooks sleep, then return nothing, in an interactive Claude Code session inside a Kelpie terminal.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] For a permission request hook and a pre-tool hook on the ask-question tool, the answer records whether the prompt shows during the wait.
- [ ] It records whether a key typed during the wait reaches the prompt.
- [ ] It records what happens when the hook returns nothing, and when it passes its timeout.
- [ ] It records the same for an elicitation hook, or says why that was not possible.
- [ ] The findings and the Claude Code version are appended under an Answer heading, and ADR 0002 is updated if they change the design.
