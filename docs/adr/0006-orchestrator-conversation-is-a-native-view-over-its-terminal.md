# The orchestrator's conversation is a native view over its terminal

The orchestrator keeps running as an interactive Claude Code session in a terminal, and Kelpie draws its own view over it. The terminal mixed the user's conversation with worker events and the orchestrator's reactions to them, which felt unnatural. Kelpie draws the conversation from the session's transcript file. It draws activity from its own socket, which every `kelpie` command and every worker event passes through. It types the user's messages into the terminal, which the user no longer types into, so nothing collides. The terminal stays one switch away for prompts the view cannot answer.

## Considered Options

- **Drive Claude Code from Swift over stream-json.** Rejected for now. The raw protocol, permission prompts over stdio and interrupts are documented only through the Agent SDK. Nobody documents whether a background command still wakes an open stream, and ADR 0003 depends on that wake-up.
- **A bundled Node helper running the Agent SDK.** Rejected. It adds a runtime to the app, and the SDK's terms limit offering claude.ai login in apps built on it.

## Consequences

- The transcript format is internal to Claude Code, so a Claude Code update can break the conversation view. The Terminal switch is the fallback.
- Kelpie typing into the terminal revives what ADR 0003 rejected, which is safe only because the user types into the native input box instead.
- The orchestrator's tools other than `kelpie` show in the conversation as collapsed lines, because Kelpie cannot tell which worker they concern.
