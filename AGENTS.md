# Kelpie

Native macOS ADE (agentic development environment) in Swift 6, SwiftUI and AppKit. macOS 26 or later, Xcode 27.

## Commands

```
make bootstrap   install xcodegen, xcbeautify, swiftlint, swiftformat and the Metal Toolchain; checks Xcode 27; runs make ghostty
make ghostty     build GhosttyKit from the commit and Zig in ghostty.pin, once per pin, about 3 minutes cold
make test        swift test on Packages/KelpieKit, no app needed; FILTER=regex runs only the matching suites and tests
make run         build, launch this checkout's app, return once it answers; prints the ping JSON; in front from a terminal, else in the background
make stop        quit this checkout's app: app.quit, then TERM, then KILL; the session hosts and their programs keep running
make release     build the Release configuration in build/Release; VERSION and BUILD_NUMBER override the ones in project.yml
make install     make release, then copy it to /Applications/Kelpie.app; it keeps its own state, apart from the debug app
make smoke       end to end on a copy of the app with its own socket: the window, real terminals, projects, text reads, exit codes, relaunch, quit
make lint        swiftformat --lint and swiftlint --strict
make format      apply swiftformat
make check       test, lint, smoke
make clean       stop, end this checkout's session hosts, then delete build/, the generated project and .build
```

`Kelpie.xcodeproj` is generated from `project.yml` by XcodeGen and is gitignored. Edit `project.yml`, never the project.

Each push to main that changes more than the root Markdown files or `docs/` runs `.github/workflows/release.yml`. It tags `vX.Y.Z` and publishes a zipped arm64 app as a GitHub release. `scripts/next-version.sh` picks the version from the commits since the last tag: `:boom:` bumps major, `:sparkles:` bumps minor, anything else bumps patch. Tags hold the version, so `MARKETING_VERSION` in `project.yml` only seeds the first release. Installed copies download each release and restart into it, as `docs/features/updates.md` describes.

The user runs Kelpie from this checkout. `make run` stops that app before it launches the new build, `make stop` and `make clean` stop it, and `scripts/end-sessions.sh` ends its sessions, so ask before you run them. Terminals get empty `KELPIE_*` variables, and an empty `KELPIE_SESSIONS` falls back to the folder of the checkout, so `end-sessions.sh` in a Kelpie terminal ends this agent too. `make smoke` runs a copy on its own socket and leaves the user's app alone.

## Driving the running app

`bin/kelpie` talks to this checkout's app over a Unix socket. The path comes from `scripts/socket-path.sh` and reaches the app as `KELPIE_SOCKET`, so worktrees never touch each other's app. Results are one JSON line on stdout. Errors are JSON on stderr.

```
bin/kelpie ping                              version, pid, bundlePath
bin/kelpie state                             the visible window, projects, the selected project, terminals
bin/kelpie commands                          registered command ids and titles
bin/kelpie invoke terminal.new [key=value]   run a command exactly as its menu item would
bin/kelpie screenshot out.png [--window N]   PNG of a window as the screen shows it, no permission needed
bin/kelpie text [--terminal N] [--lines N]  terminal text with scrollback, capped at 8 MiB
```

| Exit | Meaning | Next step |
|---|---|---|
| 1 | The app returned a failure | Read the message |
| 2 | App not reachable | `make run` |
| 3 | Timeout, main thread likely blocked | `scripts/debug.sh sample` |
| 4 | Garbled or missing reply | Rebuild with `make run` so app and CLI match |
| 5 | Could not write the screenshot file | Check the path |
| 64 | Usage error | `bin/kelpie <subcommand> --help` |

- **Pass `--timeout 60`** to `worktree.create` and `worktree.delete`. Hooks and LFS can make git slower than the 5 s reply timeout.
- **`force=true` stops the user's programs and agents** on `terminal.close`, `terminal.closeOthers`, `project.remove` and `worktree.delete`. In the user's app, pass it only after the user agrees. In `make smoke` or a copy with its own socket, pass it freely.
- **Never take the focus from the user.** `scripts/run.sh` opens the app with `open -g` when its output is not a terminal, as from an agent or `make smoke`, and the app never activates itself. Do not activate it with lldb, `osascript` or a plain `open` without asking first.
- **Some commands bring another app to the front:** `files.showInFinder`, `orchestrator.showWorkflows`, `files.openWith`, `pullRequest.open`, `jiraIssue.open`, `issue.open`, and `markdown.follow` with a web link. Run them only in cases that fail, or ask first.

## Features

Each file in `docs/features/` describes one feature: its commands and arguments, its `state` fields, its behaviour and its gotchas. Read the file before you drive the feature, change its behaviour, or edit a type that the table lists for it. When a change alters a command, an argument, a `state` field or what the user sees, update the file in the same commit.

| File | Covers | Types and paths |
|---|---|---|
| `window.md` | The window, title bar, toolbar, inspector and history | `MainWindow`, `WindowRefresh`, `MainView`, `WindowChrome`, `WindowToolbar`, `WindowDragArea`, `WindowTitle`, `DividerView`, `Inspector`, `HistoryStep` |
| `sidebar.md` | The sidebar, projects, project order, sorting and grouping | `Sidebar*`, `SidebarSplit`, `FolderPresence`, `ProjectDrag`, `ProjectPicker`, `WorktreeRow*`, `DetachedRowView` |
| `terminals.md` | Terminals, running programs, close alerts and panes | `TerminalStack`, `DropOverlay`, `PaneTabs`, `PaneLayout`, `CloseAlert`, KelpieTerminal |
| `sessions-and-agents.md` | Session hosts, the relay, agent status, resume and quit | KelpieSession, KelpieSessionHost, KelpieSessionCLI, KelpiePTY, KelpieAgents, `MainWindow+Sessions`, `MainWindow+Agents` |
| `settings.md` | The settings window, terminal and editor settings, themes and the app icon | `Settings*`, `BuiltInSettings`, KelpieThemes, `ThemeCatalog`, `scripts/editor-themes.sh`, `DockIcon`, `App/AppIcon.icon`, `scripts/app-icons.sh` |
| `companion-worktrees.md` | Companion worktrees: edits that link another checkout, the links and `companion.unlink`, the sidebar fold and mark, deletion and the orchestrator | `Workspace+Companions`, `CompanionLink`, `CompanionUnlinkRequest`, `CompanionSnapshot`, `MainWindow+Companions`, `OutsideCheckouts`, `SidebarCompanions`, `CompanionList`, `CompanionMark`, `WorkerCompanion`, `GitWorktrees.checkout(holding:)` |
| `worktrees.md` | Creating and deleting worktrees | `GitWorktrees`, `WorktreeTasks`, `WorktreeRequest`, `WorktreeStart`, `WorktreeCheckout`, `ListedBranch`, `WorktreeForm`, `WorktreeSheet`, `WorktreeSheetField`, `WorktreeSourceField`, `WorktreeBaseField`, `WorktreeFolderField`, `SuggestionPanel`, `BranchSuggestionPanel`, `MainWindow+WorktreeSheet`, `WorktreeDeletionAlert`, `MainWindow+Deletion` |
| `files-and-markdown.md` | The Files section and the markdown reader | `KelpieUI/Files`, `Markdown*` |
| `browser.md` | Browser tabs and the Web Inspector | `Browser*`, `WebInspector`, `InspectorDock` |
| `extensions.md` | Chrome extensions in browser tabs: install, the Web Store, buttons and popups, updates and the Extensions settings | KelpieCore/WebExtensions, KelpieUI/WebExtensions, `ExtensionFile`, `ExtensionsPage`, `MainWindow+Extensions` |
| `pull-requests.md` | The pull request badge, card and section | `PullRequest*`, `GitHubPullRequests`, `CommitStatusHistory`, `ToolProcess`, `CommentCard`, `CommentMarkdown` |
| `jira-and-issues.md` | Jira settings, the issue badge, worktrees from issues and the Issue section | KelpieJira, `Jira*`, `Issue*`, `KeychainSecrets` |
| `source-control-and-diffs.md` | The Source Control section, reviews, gutter marks and highlighting | `SourceControl*`, `Diff*`, `SplitDiffView`, `GitChanges*`, `GitChangeOutput*`, `GitFolders`, `Grammar`, `Highlighter` |
| `updates.md` | The app updating itself: the release check, the download, the restart when idle and its setting | KelpieUpdate, KelpieCore/Updates, `UpdateTasks`, `MainWindow+Updates`, `AppCommands+Updates`, KelpieCLI `UpdateInstall`, `App/Info.plist` |
| `claude-usage.md` | The Claude usage badge and popover in the title bar | KelpieCore/Usage, KelpieUsage, KelpieUI/Usage, `MainWindow+ClaudeUsage` |
| `control-panel.md` | The Control Panel board of agents, its filter, swimlanes and cards, the waiting badge and notifications | `AgentBoard`, `BoardCard`, `ToolActivity`, `ControlPanelSnapshot`, `SessionTokens`, `WaitingNotices`, KelpieUI/ControlPanel, `MainWindow+ControlPanel`, `MainWindow+Waiting` |
| `conversations.md` | Claude Code conversations in any tab and in the orchestrator: the tab mode, the new conversation entry, its setting and images, the input, subagents and prompts | KelpieUI/Conversations, `TabMode`, `TabModes`, `Conversation`, `Outbox`, `ClaudeTranscripts`, `SubagentFiles`, `MessageImages`, `ImageFolder`, `ClaudeCode+Conversation`, `MainWindow+Conversation`, `AppCommands+Conversations`, `ImageSaving`, `ReplyLinks`, `GitHubItem`, `GitHubLinkTasks`, `MainWindow+ChipLinks`, `FenceHighlights` |
| `orchestrator.md` | The orchestrator space, its folder, settings, socket, plugin and launch, its workers and their cap, project listing and clones | `Space.orchestrator`, KelpieCore/Orchestrator, `OrchestratorFolder`, `WorkerFile`, `OrchestratorSnapshot`, `WorkerSnapshot`, `WorkerDetails`, `IssuePullRequests`, `AgentSteer`, `ClaudeCode+Orchestrator`, `SocketPath+Orchestrator`, `OrchestratorResponder`, `Agents/kelpie-orchestrator-plugin`, `scripts/embed-cli.sh`, `MainWindow+Orchestrator`, `MainWindow+Workers`, `MainWindow+WorkerSteering`, `MainWindow+WorkerQuestions`, `MainWindow+Approvals`, `Orchestration`, `WorkerDashboard`, `WorkerPlacement`, `WorkerApproval`, `WorkerQuestion`, KelpieUI/Orchestrator, `WorkerEvent`, `WorkerEvents`, `WorkerHandover`, `WorkerStartForm`, `MainWindow+Handover`, `MainWindow+Preview`, `ColumnEdgeView`, `Workflow`, `WorkflowsSection`, `AgentListing`, `ProjectClone`, `GitRepositories`, `MainWindow+Clones`, KelpieCLI `Worker`, `Workflows`, `Agents`, `Projects` and `Wait` |

## Verifying a UI change

1. `make run`, after you ask as Commands says.
2. Drive it with `bin/kelpie invoke …` and inspect with `bin/kelpie state`.
3. `bin/kelpie screenshot build/check/shot.png`, then Read the PNG.
4. Before committing, run the tests that cover the change, as Choosing tests says.

`bin/kelpie screenshot` shows the window as the screen does, with Liquid Glass and the Metal terminals. It needs no Screen Recording permission and works when other windows cover Kelpie. A copy that `open -g` keeps in the background shows grey window buttons. Read terminal text with `bin/kelpie text`.

## Choosing tests

Never run the whole suite for a small change.

- While you work, `make test FILTER=<regex>` runs the suites of the changed types, for example `make test FILTER='WorktreeNameFieldTests|GitWorktreesTests'`.
- The final run covers the test target of each module you changed, for example `make test FILTER='KelpieGitTests|KelpieUITests'`. Run all of `make test` only for a change in KelpieCore types that many modules use.
- `make lint` before each commit.
- `make smoke` takes about a minute. Run it only when the change alters what only the running app shows: launch, quit and relaunch, sessions, the socket, or a command that the smoke checks and no unit test covers. Run it once when the work is done, not after each edit.
- `make check` runs all of them. Run it only when the user asks.
- Live tests run only with a switch. `KELPIE_LIVE_CLAUDE=1` checks the flag tables in `ClaudeCode` against the installed claude. `KELPIE_LIVE_GITHUB=1` runs the live test in `GitHubPullRequestsTests`. `KELPIE_LIVE_JIRA=1` with `KELPIE_JIRA_SITE`, `KELPIE_JIRA_EMAIL`, `KELPIE_JIRA_TOKEN` and `KELPIE_JIRA_KEY` runs `JiraCloudLiveTests` against a real site.
- `KELPIE_BENCH=1 make test FILTER=ConversationScrollBenchmark` scrolls a long conversation in a window behind the others and prints the main thread's busy time per frame. Run it before and after a change to `KelpieUI/Conversations` that touches the conversation's rows. `KELPIE_BENCH_SHOTS=<folder>` writes what the list shows as PNG files instead.
- `KELPIE_BENCH=1 make test FILTER=EditorScrollBenchmark` scrolls a 20,000-line file the same way. Run it before and after a change to `EditorView`, `EditorTextView` or `LineNumberRuler`. Compare the `cpu` figure of each line, since a busy machine stretches the frame times by more than twice.
- `KELPIE_BENCH=1 make test FILTER=SessionThroughputBenchmark` pushes 40 MB of output through a session host to a fast and a slow reader, and replays a snapshot to a second relay. Run it before and after a change to `SessionHost` or its clients, and compare `host-cpu`. `KELPIE_SESSION_EXECUTABLE=<path>` runs another build of `kelpie-session`, such as `.build/release/kelpie-session` from `swift build -c release --product kelpie-session`.

## Debugging

```
scripts/logs.sh [--last 5m | --follow]        os_log of this checkout's app; run --follow in the background
scripts/debug.sh bt                           lldb backtrace of all threads, then detach
scripts/debug.sh sample [seconds]             sample the process, for hangs and exit-3 timeouts
scripts/crash.sh [--since EPOCH] [--wait N]   summary of the newest Kelpie crash report
```

While the window refreshes, `scripts/logs.sh --follow` prints one `window refreshes: runs N in M ms, terminal N, agent N` line a second, with the refreshes that ran, the main-thread time they took and how often each source asked. Instruments shows the intervals `refresh`, `arrange`, `sidebar rows` and `editor colours` under Points of Interest.

`scripts/debug.sh` needs `sudo DevToolsSecurity -enable` once per machine. All scripts print JSON errors and exit 64 on bad arguments.

## Architecture

- `App/` is the thin app target. `KelpieApp` is a SwiftUI App with only a Settings scene plus menu commands. `AppDelegate` is the composition root and owns graceful quit.
- `Packages/KelpieKit` holds everything else:
  - `KelpieCore` is the domain: `CommandRegistry`, `AppSnapshot`, `Workspace`, `PaneLayout` with its tree rules and geometry, the setting catalog `BuiltInSettings`, `SettingValues` and `SettingsSearch`, the ports `AppStateReporting`, `WindowCapturing`, `TerminalHosting`, `ProjectStoring`, `WorktreeManaging`, `SettingsStoring` and `TerminalConfiguring`, and `Log`. It never imports AppKit or SwiftUI.
  - `KelpieControl` holds the wire format, `SocketPath`, the POSIX `ControlServer` and `ControlClient`, `ControlResponder`, and `OrchestratorResponder` for the orchestrator's socket.
  - `KelpieTerminal` is the only module that imports GhosttyKit: `GhosttyRuntime`, `GhosttyTerminals`, the ported `SurfaceView` and `LoginEnvironment`.
  - `KelpieEditor` holds the TextKit 1 views: `EditorView` for file tabs, `DiffView` and `SplitDiffView` for reviews, `MarkdownView` for the reader, the tree-sitter `Grammar` and `Highlighter`, and `CommentMarkdown`.
  - `KelpieSession` holds the session socket and frames, the `Relay` and `AgentReporter`. `KelpieSessionHost` holds `SessionHost`, which owns the program and its pty. `KelpiePTY` is the C pty helper. `KelpieSessionCLI` is the `kelpie-session` executable.
  - `KelpieAgents` holds `AgentIntegrations` and `ClaudeCode`.
  - `KelpieStore` holds `ProjectFile` and `SettingsFile`, the JSON adapters for `ProjectStoring` and `SettingsStoring`, and `KeychainSecrets`, the login Keychain adapter for `SecretStoring`, `UsageHistoryFile` for `UsageHistoryStoring`, `DiskFiles` for `FileChanging`, and `OrchestratorFolder` and `WorkerFile` for `OrchestratorPreparing` and `WorkerStoring`.
  - `KelpieGit` holds `GitWorktrees`, the git adapter for `WorktreeManaging`. It runs `/usr/bin/env git` with the login environment of the terminals, so hooks and git-lfs find their tools.
  - `KelpieUsage` holds `ClaudeUsageAPI`, the URLSession adapter for `ClaudeUsageFinding`, which reads Claude Code's login through `/usr/bin/security`, and `ClaudeSessionFiles`, the adapter for `ClaudeActivityReading`, which sums tokens from Claude Code's session files, and `ClaudeTranscripts`, the adapter for `TranscriptReading`, which reads a session's last reply and its conversation.
  - `KelpieJira` holds `JiraCloud`, the URLSession adapter for `JiraIssueFinding`, with `JiraRequest`, `JiraReply`, `JiraDetailsReply` and `AtlassianDocument`.
  - `KelpieThemes` holds `VSCodeTheme` and `ScopeMap`, which read VS Code theme files, the vendored themes with `ThemeLibrary`, `ThemeFolder`, the adapter for `ThemeStoring`, and `ThemeDownloads`, the URLSession adapter for `ThemeImporting`.
  - `KelpieCore/Issues` holds the tracker-neutral `IssueDetails`, `BranchIssue`, `IssueAbsence`, `IssueDetailsRefresh` and `IssueSuggestion`. A tracker conforms to `IssueTracking` in KelpieUI, as `JiraTasks` does, and joins `IssueTasks`.
  - `KelpieUI` holds `MainWindow`, which owns the one AppKit window hosting SwiftUI and implements the ports `AppStateReporting`, `WindowCapturing` and `TerminalHosting`, plus views and menu commands. `SettingsWindow` owns the settings window and `SettingsModel`, and `AppWindows` reports both windows to the socket.
  - `KelpieCLI` is the `kelpie` executable. The app bundles it in `Contents/Helpers` for the orchestrator's terminal.
- Ports live in KelpieCore, adapters in KelpieUI, KelpieControl, KelpieStore, KelpieGit and KelpieJira, and wiring only in `AppDelegate`.

Every user action is a command in `CommandRegistry`. Menus, shortcuts and the socket all call `registry.run`, so never add a second path for the same action. A command whose caller needs a result registers with `register(answering:)` and returns a `CommandOutput`. A new command needs a descriptor in `KelpieCore/Commands/BuiltInCommands.swift`, a handler in `KelpieUI/Commands/AppCommands.swift`, and a menu entry in `RegistryCommands` if it belongs in a menu.

## Conventions

- Swift 6 language mode with strict concurrency. UI, registry and responder are `@MainActor`.
- Tests use Swift Testing. No mocks of behaviour. Transport tests use real sockets under `/tmp`.
- Log through `Log.<category>`. Mark interpolations `privacy: .public` only when they hold no secrets, and never log command argument values.
- The Jira token never enters the settings file, `state`, the log or a command.
- A command opens only a link or an ID that the UI shows, never a URL that the socket gives it.
- Commits use gitmoji with a space, for example `:sparkles: add worktree list`.

## Gotchas

- macOS ships GNU Make 3.81, which ignores `.SHELLFLAGS`. Put `set -o pipefail;` inside piped recipes.
- zsh has a builtin `log`. Use `/usr/bin/log` in ad-hoc commands.
- xcodebuild exits 70 until `sudo xcodebuild -runFirstLaunch` has run on the machine.
- `make run` without `KELPIE_WORKSPACES` creates worktrees in the real `~/kelpie/workspaces`. Set it to a temporary folder for experiments.
- `make smoke` relaunches the app three times and leaves no hosts behind, because its trap runs `scripts/end-sessions.sh` on the temporary `KELPIE_SESSIONS`. A Unix socket path is limited to 103 bytes, so that folder and the test fixtures live under `/tmp`, never under the long temporary folders of Foundation.
- Session hosts outlive an app update and keep running the old `kelpie-session`. Keep `SessionFrame` and the arguments of `kelpie-session report` backward compatible, or open terminals drop after an update.
- The session helper is `Contents/MacOS/kelpie-session`. Keep its name lowercase so `scripts/stop.sh`, which matches `Contents/MacOS/Kelpie`, never kills it.
- Drive keys and clicks in the running app with lldb: `@import AppKit`, then `sendEvent:` a `keyEventWithType:` or `mouseEventWithType:` event to `[NSApp windowWithWindowNumber:N]`. Read the first responder class the same way.
- `MainWindow.swift` is at the SwiftLint type and file length limits. Put new behaviour in an extension or a helper type, as `MainWindow+State.swift` and `WorktreeTasks` do.
- `NSWindow(contentViewController:)` builds the SwiftUI body inside `MainWindow.init`, before `model.window` is set. Views call `WorkspaceModel` methods, never closures stored on the model, or a button keeps a stale action.
- SwiftFormat removes `self.` inside `Logger` interpolations, and Swift 6 then fails to compile. Read the property into a local first.
- Debug ad-hoc signatures carry `get-task-allow` but not the hardened-runtime flag. Recheck this when release signing lands.
- macOS ties a Desktop, Documents or Downloads grant to the code signature. An ad-hoc signature changes with each build, so programs in the terminals bring the prompts back. Put `KELPIE_SIGN_IDENTITY = <name>` from `security find-identity -v -p codesigning` in the gitignored `local.mk`, and the build signs the app and its helpers with it.
- Ghostty's own crash handler catches crashes, so `scripts/crash.sh` finds nothing. Files land in `~/.local/state/ghostty/crash/`. Attach lldb for a backtrace.
- Ghostty keeps the keys it binds, so a menu key never fires from a terminal. `kelpie.ghostty` unbinds ⌘, and ⌘⇧, for Settings, and ⌘R and ⌥⌘I for the browser. Unbind a new menu key there too.
- Ghostty reads `GHOSTTY_RESOURCES_DIR` once in `ghostty_init`. The app finds its themes through the bundled terminfo, but `swift test` has no bundle, so `make test` exports the variable. A bare `swift test` fails the named theme loads.
- The Makefile compiles all C code with `-O2` in debug builds: `GCC_OPTIMIZATION_LEVEL=2` for xcodebuild, which reaches the package targets, and `-Xcc -O2` for `swift test`. At `-O0` a full tree-sitter parse of a 500 KB Swift file takes 300 ms instead of 96 ms. A build from Xcode itself or a bare `swift test` has no such flag. Step through tree-sitter or KelpiePTY in lldb with a build without them.
- Parallel tests that call `NSEvent(cgEvent:)` race the lazy setup of HIToolbox and abort the test process with a heap error. Keep such suites on the main actor.
- `NSCursor.arrow` and `NSCursor.iBeam` are nil in a test process until `NSApplication.shared` exists, and a failed `#expect` on them traps inside Swift Testing with no message. `TerminalCursorTests` holds the application for this reason.
- `NSColor.textBackgroundColor` resolved outside a window's appearance is darker than the window draws it, so a pixel test compares with another pixel of the same image.
- `#expect` can report a `CGFloat` and a `Double` that both print 240.0 as unequal. Convert both sides to `Double` in assertions.

## Agent skills

### Issue tracker

Issues and specs live as local markdown files under `.scratch/<feature>/`. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default triage roles, each recorded as a `Status:` line in the issue file. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
