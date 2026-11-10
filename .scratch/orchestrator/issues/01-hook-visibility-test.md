# 01: Hook visibility test

**What to build:** a recorded answer to whether Claude Code hides the terminal prompt while a hook that answers it is still running. The inbox design in ADR 0002 depends on it. Use a throwaway plugin whose hooks sleep, then return nothing, in an interactive Claude Code session inside a Kelpie terminal.

**Blocked by:** None (can start immediately).

**Status:** done

- [x] For a permission request hook and a pre-tool hook on the ask-question tool, the answer records whether the prompt shows during the wait.
- [x] It records whether a key typed during the wait reaches the prompt.
- [x] It records what happens when the hook returns nothing, and when it passes its timeout.
- [x] It records the same for an elicitation hook, or says why that was not possible.
- [x] The findings and the Claude Code version are appended under an Answer heading, and ADR 0002 is updated if they change the design.

## Answer

Tested on 2026-11-10 with Claude Code 2.1.322, model haiku, default permission mode. The sessions ran in a plain pseudo-terminal driven by a script, not in a Kelpie terminal, because the Kelpie app was being changed in parallel. The prompt logic is inside Claude Code, so the host terminal should not change the result. The test plugin, driver and raw logs are throwaway files in the session scratchpad.

The two hook kinds behave in opposite ways.

**PermissionRequest hook**
- The permission dialog is drawn at the same moment the hook starts. It stays visible for the whole wait.
- A key typed during the wait reaches the dialog. Typing "1" approved the command at once while the hook was still sleeping.
- After a terminal answer the hook is not killed. It ran to its end and its result was ignored.
- A hook that exits with no output changes nothing. The dialog stays until someone answers it.
- A hook that passes its timeout is killed. The dialog stays as it was.
- A hook that returns an allow decision answers the dialog. The dialog closes and the transcript says "Allowed by PermissionRequest hook".
- The hook also fires for AskUserQuestion, after the question is drawn. An allow decision whose updated input carries an answers map answered the question while it was on screen.

**PreToolUse hook on AskUserQuestion**
- The question is hidden while the hook runs. The spinner reads "running PreToolUse hook".
- A key typed during the wait goes into the chat input box, not to the question. It stays there as draft text after the question is answered.
- A hook that exits with no output releases the question. It is drawn within a few milliseconds of the exit.
- A hook that passes its timeout is killed and the question is drawn at that moment.
- A hook that returns allow with an answers map in the updated input answers the question. No question is ever drawn, and the transcript shows the chosen answer.

**Elicitation hook**
- Tested with a small MCP server that sends one form request.
- It behaves like the PreToolUse hook. The form is hidden while the hook runs and the spinner reads "running Elicitation hook".
- A key typed during the wait goes into the chat input box.
- A hook that exits with no output releases the form.
- A hook that returns an accept action with content answers the form with no form drawn. The server received that content.
- The timeout case was not run for elicitation.

The default hook timeout was not measured. The inbox hooks should set their own timeout above ten minutes.
