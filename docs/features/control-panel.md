# Control Panel

The Control Panel is a board of every agent in every space. It opens from the Control Panel row above the Scratchpad, from View > Show Control Panel with ⇧⌘A, or with `invoke controlPanel.show`. It covers the terminals of the selected space, which keep running behind it. Selecting a space or a terminal, opening a new tab, a click on a card and Escape all leave it. Opening it is no step of the back and forward history, and the inspector keeps showing the selected space.

Board: the header shows Agents with a summary such as "2 need you · 4 working · 1 done · 1 idle". The columns are Needs You, Working, Done and Idle, each with its count. Needs You is tinted orange and lists the longest wait first. The other columns list the latest change first. With swimlanes by project each project with a shown agent gets a lane, in sidebar order, and agents of the Scratchpad get a lane of their own.

Card: the state icon, the tab title and the time in state, which counts seconds while the agent waits. Then the project dot, the project and the branch. Then a line by state: the question while waiting, with a button per option when the agent offers choices and Open Terminal, the current tool and its target with the last prompt while working, Finished with the last prompt when done, and the last prompt when idle. An agent with subagents adds one line: a branch icon, an icon per subagent with the running ones first, at most five and then "+N", and a count such as "2 of 3 subagents running". A narrow column drops the word subagents first, then the icons. A hover lists each subagent's type and task, and VoiceOver reads the count with the card. The footer holds the pull request and Jira badges, the model and tokens of the agent session, and a sparkline of tool starts over the last four minutes, in buckets of 15 s. The model and tokens come from the agent session's file, `projects/*/<session>.jsonl` under `CLAUDE_CONFIG_DIR` or `~/.claude`. `ClaudeSessionFiles` reads it every 10 s while the panel shows, from where the last read stopped, and never decodes the conversation. Tokens count input, output and cache writes, as the usage popover does. A card without a session file shows neither. A right click on a card offers Open Terminal, and on a done or idle agent also Close Tab, which VoiceOver gets as an action. Close Tab takes the path of ⌘W, so it asks first, because closing ends the agent. A click, or Return on the selected card, runs `terminal.select` for its tab. A button runs `agent.answer` for its option, as described in [sessions-and-agents.md](sessions-and-agents.md): Allow, Always Allow and Deny on one row for a permission dialog, or the numbered options of a single AskUserQuestion. The first option is orange and Deny is red. Always Allow is Claude Code's second option, whose scope the terminal shows. Several questions, multiple choice, typing a reason and elicitation forms stay in the terminal, so those cards show only Open Terminal. With a waiting card selected, the keys 1 to 9 answer that option. Arrow keys move the selection: Up and Down walk the cards column by column, and Left and Right keep the row in the next column with cards.

Toolbar: the text filter matches the tab title, branch, project name and Jira key, ignoring case. One toggle per project with an agent hides or shows its agents. The Scratchpad has no toggle. The segmented control switches between no swimlanes and swimlanes by project. They all run the commands below, and neither is saved across launches.

Commands:

```
bin/kelpie invoke controlPanel.show
bin/kelpie invoke controlPanel.filter [text=...] [hidden=1,3]
bin/kelpie invoke controlPanel.lanes by=none|project
bin/kelpie invoke agent.answer terminal=N option=K
```

A missing argument of `controlPanel.filter` keeps its value, and an empty `hidden=` shows every project. While the panel shows, the window title is Control Panel and the subtitle counts the waiting agents. `state` reports `controlPanel` on the window with `isShown`, `query`, `hidden`, `lanes` and `board`, a list of lanes, each with its `project` and its four `columns` of `state` and `terminals` in board order. The board in `state` is filled also while the panel is hidden. Each terminal's `agent.detail` holds the prompt, tool, target and question that the cards show, as [sessions-and-agents.md](sessions-and-agents.md) describes.

## Gotchas

- The panel is no `Space`. `MainWindow` keeps it in `ControlPanelBoard` and copies it to `WorkspaceModel`. A new `Space` case would touch every exhaustive switch and the saved selection.
- The board is a SwiftUI overlay on `TerminalStackPane`, and the stack stays in the hierarchy, because surfaces must stay attached to `TerminalStack`. `sync()` hands the stack an unfocused show while the panel shows, and the panel takes the keys, so no hidden terminal gets typing.
- Leaving the panel for the focused terminal changes no focused tab, so `TerminalStack` would not make it first responder. `apply(selection:)` gives it the keys itself, unless the sidebar has them.
- A detail change in the same state refreshes only the board, through `syncControlPanel()`, because a tool starts every few seconds per agent.
- Project colours follow the order of `projects`, so moving a project changes its colour.
