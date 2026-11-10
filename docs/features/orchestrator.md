# Orchestrator

The orchestrator is one Claude Code session for the whole app, which starts workers and talks to them on the user's behalf, as `.scratch/orchestrator/spec.md` describes. Terms follow `GLOSSARY.md`.

Space: the orchestrator is a space of its own, `Space.orchestrator`, with panes, tabs, history and a saved layout like any other space. It belongs to no project. Its row sits in the sidebar between the Control Panel row and the Scratchpad, and the window title reads Orchestrator. `invoke space.select space=orchestrator` selects it, as a click on the row, Up and Down in the sidebar, and Back and Forward to one of its tabs do. The projects file keeps the selection as `isOrchestratorSelected`, and the layout file keeps the space as kind `orchestrator`. The inspector shows its folder in Files, and Source Control, Pull Request and Issue say that the Orchestrator has none, with the absence `orchestrator` in `state`.

Start: selecting the space starts the orchestrator when the space holds no terminal. A click on the row while it is selected and empty starts it too, and so does a launch that restores the space selected and empty. Otherwise the space shows the same session. Kelpie first writes the folder's Claude Code settings, then opens a terminal in the folder that runs:

```
'claude' '--plugin-dir' '<Resources>/kelpie-orchestrator-plugin' \
  '--append-system-prompt-file' '<Resources>/kelpie-orchestrator-plugin/system-prompt.md' \
  '--disallowedTools' 'Edit,MultiEdit,Write,NotebookEdit'; exec <login shell>
```

The login shell takes the tab when Claude Code quits, as on resume. `terminal.new` in the space starts a plain shell in the folder.

Resume: the hooks of Kelpie's own plugin report the flags, and `ClaudeCode` keeps all three in its flag tables, so a relaunch runs `'claude' <the same flags> '--resume' <id>` through the resume of [sessions-and-agents.md](sessions-and-agents.md). `--append-system-prompt-file` and `--system-prompt-file` are missing from `claude --help` 2.1.322 but take a value, so the tables list them by hand.

Plugin: `Agents/kelpie-orchestrator-plugin` is bundled in `Contents/Resources`. It holds `system-prompt.md` and the `kelpie` skill in `skills/kelpie/SKILL.md`, which documents the orchestration commands. It has no hooks. Only the orchestrator loads it, through `--plugin-dir`. Every terminal, the orchestrator's included, keeps Kelpie's hook plugin through `CLAUDE_CODE_PLUGIN_DIRS`. A ticket that adds an orchestration command documents it in the skill.

Folder: `KELPIE_ORCHESTRATOR`, which `scripts/run.sh` sets to `<socket without .sock>-orchestrator` for each checkout and `CheckoutEnvironment` derives the same way. Without it the folder is `~/Library/Application Support/Kelpie/orchestrator-<variant>`. `make smoke` uses a temporary folder. Kelpie owns `<folder>/.claude/settings.json` and rewrites it whole on each start:

```json
{
  "permissions": { "allow": ["Bash(kelpie)", "Bash(kelpie *)"] },
  "sandbox": { "network": { "allowUnixSockets": ["<orchestrator socket>"] } }
}
```

The user's own settings for the orchestrator go in `settings.local.json` next to it.

Socket: the orchestrator's socket is the control socket with `-orchestrator.sock` in place of `.sock`, from `SocketPath.orchestrator`. When that path passes the 103-byte limit, it moves to `/private/tmp/kelpie-<uid>/orchestrator-<hash>.sock`, where the hash is the first 8 hex digits of the SHA-1 of the control socket path. Nothing listens on it yet.

`state` reports `orchestrator` with `isSelected`, `folder`, `socket` and `terminals`, the IDs of its terminal tabs. Its terminals and layouts report no `project` and no `worktree`, as the Scratchpad's do, so tell them apart by that list. On the Control Panel its card names Orchestrator as the project.

## Gotchas

- `KELPIE_ORCHESTRATOR_CLAUDE` replaces `claude` in the start command. `make smoke` points it at a script that prints its arguments, so the smoke needs no Claude login. `scripts/run.sh` forwards it, and terminals get it blanked like the other `KELPIE_*` variables.
- The saved flags hold paths into the app bundle. A resume after the app moved points at the old bundle, and Claude Code fails on the missing prompt file.
- Claude Code asks once whether to trust the folder, and it applies the folder's settings only after that.
- The `kelpie` tool is not on the orchestrator's `PATH` yet. The allow rules match the command by name.
- The sidebar selects a space on Up and Down, so arrowing onto the Orchestrator row starts the orchestrator.
- With swimlanes by project the board groups cards by project, so the orchestrator's card shares the lane without a project with the Scratchpad's agents, under the name of the first card.
