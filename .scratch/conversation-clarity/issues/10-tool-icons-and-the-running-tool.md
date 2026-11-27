# 10: Tool icons and the running tool

**What to build:** Each tool line gets an icon for its kind, the folded group shows the icons of the kinds it holds, and unfolded lines show the command or file in monospace. The thinking line names the latest tool call of the running turn. See the spec's "Tools and the thinking line".

**Blocked by:** None (can start immediately)

**Status:** resolved

- [x] A tool call knows its kind: shell, read, edit, search, web, skill, MCP or other
- [x] The folded line shows up to three kind icons before its summary
- [x] The conversation reports the running tool only for a tool group after the last reply
- [x] The thinking line shows its label, or "Thinking…"
