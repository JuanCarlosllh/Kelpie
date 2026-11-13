# 02: The move command and the drop rule

**What to build:** `files.move paths=… into=FOLDER`, answering with the new paths, and the pure drop rule that the outline will use in ticket 05. After a move the list shows the result. See "One command for every move", "Lists of paths travel one per line", "The drop rule is plain KelpieCore code", "Paths are checked as before" and "After a move" in the spec.

**Blocked by:** 01

**Status:** ready-for-agent

- [ ] A shared KelpieCore helper reads a `paths` argument, one absolute path per line, and the move request uses it. Ticket 04 reuses it.
- [ ] `files.move` checks each path as rename and trash do, refuses the root, a path outside the root, a missing path and a target that is not a folder inside the root, and answers with the new paths.
- [ ] A command output for several paths exists, and the CLI prints it as JSON.
- [ ] The drop rule decides the receiving folder for a folder row, a file row and no row, refuses a folder into itself or below itself, and reports a no-op when every entry already sits in the target. It has its own pure tests.
- [ ] After a move the window rereads the source folders and the target, opens the target, and selects the moved rows at their new paths once the reload shows them. The selection API may stay single-row until ticket 03 lands; select what the outline allows.
- [ ] The Scratchpad refuses the command with the existing message.
- [ ] The feature doc describes `files.move` and the `paths` argument.
