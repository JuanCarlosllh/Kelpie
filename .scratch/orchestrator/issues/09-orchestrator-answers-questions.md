# 09: The orchestrator answers questions

**What to build:** a worker's question reaches the user and the orchestrator at the same time. Whoever answers first wins, and the inbox shows who answered. Permission prompts and approvals stay with the user. See the Inbox section of the spec.

**Blocked by:** 05, 07

**Status:** ready-for-agent

- [ ] Wait exits with a question event when an owned worker asks a question.
- [ ] An inbox command lists pending items. An answer command answers a question of an owned worker.
- [ ] Answer fails for a permission prompt, an MCP question, an approval, or an agent that is not an owned worker.
- [ ] The first answer wins. A later answer from the other side fails with a clear error.
- [ ] The inbox shows whether the user or the orchestrator answered.
- [ ] The commands skill and the feature doc describe inbox and answer.
