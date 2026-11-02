# Kelpie

Native macOS ADE (agentic development environment) in Swift 6, SwiftUI and AppKit. macOS 26 or later, Xcode 27.

## Commands

```
make bootstrap   install xcodegen, xcbeautify, swiftlint, swiftformat and the Metal Toolchain; checks Xcode 27; runs make ghostty
make ghostty     build GhosttyKit from the commit and Zig in ghostty.pin, once per pin, about 3 minutes cold
make test        swift test on Packages/KelpieKit, no app needed; FILTER=regex runs only the matching suites and tests
make run         build, launch this checkout's app in the background, return once it answers; prints the ping JSON
make stop        quit this checkout's app: app.quit, then TERM, then KILL; the session hosts and their programs keep running
make smoke       end to end on a copy of the app with its own socket: the window, real terminals, projects, text reads, exit codes, relaunch, quit
make lint        swiftformat --lint and swiftlint --strict
make format      apply swiftformat
make check       test, lint, smoke; the whole suite, only when the user asks for it
make clean       stop, end this checkout's session hosts, then delete build/, the generated project and .build
```

`Kelpie.xcodeproj` is generated from `project.yml` by XcodeGen and is gitignored. Edit `project.yml`, never the project.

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

Kelpie has one main window. The sidebar runs to the top edge, holds the window buttons, and lists the Scratchpad and the projects. The title bar above the panes is a toolbar for window controls, with the sidebar button above the sidebar and the inspector's section buttons at its right end, and the tab strips sit below it. Beside the sidebar it shows the title of the space, with the branch or the detached commit below it, as in Tower. `state` reports both as `title` and `subtitle` of the window. Each space owns its terminals, which show as tabs. Closing the window hides it, and its terminals keep running.

Terminals: `invoke terminal.new [command=...] [cwd=/abs/path] [env.NAME=value]`, `invoke terminal.close [terminal=N]`, `invoke terminal.closeOthers [terminal=N]` and `invoke terminal.select terminal=N`. A new terminal starts in the folder of the selected space, or in home for the Scratchpad. Terminal IDs and exit codes are in `state`. `hasActivity` is true after a bell or a finished command in a tab that is not on screen, until the tab shows.

Sidebar: `invoke sidebar.toggle` hides or shows the sidebar, as the toolbar button and View > Hide Sidebar do. `invoke sidebar.focus` shows the sidebar and gives it the keys, as View > Focus Sidebar does. Up and down then select spaces, left and right close and open projects, and Return, Tab or Escape give the keys to the terminal. A click on a row also gives the keys to the terminal. `state` reports `isSidebarVisible` and `isSidebarFocused` for the window. The sidebar opens 280 pt wide, a drag sets it from 200 to 400 pt, and the layout file keeps the width for the next launch.

Inspector: `invoke inspector.toggle` shows or hides the inspector on the right of the terminals, as View > Show Inspector with ⌃⌘I does. The section buttons at the right end of the title bar work as in Keynote: a click shows the inspector at that section, and a click on the shown section hides it. Only the shown section is highlighted. `invoke inspector.select section=files|sourceControl|pullRequest` shows it at that section. `state` reports `isInspectorVisible` and `inspectorSection` for the window. Source Control is described under Source control, and Pull Request under Pull requests. The inspector is a SwiftUI `.inspector` on the `NavigationSplitView`, which wraps the sidebar's split view in a split view of its own, and the toolbar's `.inspectorTrackingSeparator` follows it. SwiftUI keeps the terminals at least as wide as the inspector, so opening it needs the sidebar column plus twice the inspector width. A narrower window grows to that width first, moves left at the screen edge, and hides the sidebar only when the screen is too narrow. Its open state, section and width are not saved across launches.

History: `invoke history.back` and `invoke history.forward` move through the tabs the user was in, in any space, as the arrows before the title, Go > Back and Go > Forward with ⌃⌘[ and ⌃⌘], and the mouse side buttons do. A closed tab drops out, and a space with no tabs is no stop. At either end the commands do nothing. `state` reports `canGoBack` and `canGoForward` for the window. The history is not saved across launches.

Settings: `invoke settings.open [key=terminal.font-size | section=terminal]` shows the settings window, as Kelpie > Settings… and ⌘, do. `invoke settings.set key=K value=V` and `invoke settings.reset key=K` change one setting. A toggle takes `true` or `false`, a number takes a value in the range and step of its row, and a choice takes the value that the error message lists. `state` reports `settings` with the `window` number while it is visible, the `section`, the search `query` and the changed `values`. The settings window is not in `windows`. The values live in `KELPIE_SETTINGS`, a JSON file that `scripts/run.sh` sets next to the socket. Kelpie writes the terminal values as a Ghostty file next to it, which Ghostty loads after the user's Ghostty config and before the bundled `kelpie.ghostty`, and swaps the new config into running terminals. `terminal.theme-light` and `terminal.theme-dark` take a Kelpie theme id such as `macos-light`, `catppuccin-mocha` or `minimal-kiwi`. Kelpie writes both as one Ghostty `theme = light:…,dark:…` line, fills an unset slot with the macOS theme of its mode, and follows the macOS appearance live.

Projects: `invoke project.add path=/abs/folder`, `invoke project.remove [project=N]` and `invoke space.select space=scratchpad|N|/abs/worktree`. `scripts/run.sh` passes `KELPIE_PROJECTS`, a projects file for each checkout next to its socket. `make smoke` uses a temporary file.

Sessions: each terminal runs in its own `kelpie-session host` process, which owns the program and survives quit, crash and force quit of the app. The tab runs `kelpie-session attach`, a relay that connects to the host or starts it. The app saves the layout to `KELPIE_LAYOUT` and reconnects every tab on launch. Records and sockets live in `KELPIE_SESSIONS`, one folder per checkout that `scripts/run.sh` sets next to the socket. `state` reports the `session` of each terminal. `scripts/end-sessions.sh` ends the hosts of this checkout; `make stop` keeps them. A host that is ended, by a tab close, `end-sessions.sh` or a shutdown, reports no exit and no agent change, so its tab stays. A tab whose host is gone comes back as a login shell in its folder, or resumes its agent, and a tab whose program exited is dropped. A debug app that login, the Dock or Finder opens gets no variables from `scripts/run.sh`, so `CheckoutEnvironment` derives the same files from its bundle path. The helper is `Contents/MacOS/kelpie-session`; keep its name lowercase so `scripts/stop.sh`, which matches `Contents/MacOS/Kelpie`, never kills it.

Agents: the bundled Claude Code plugin in `Contents/Resources/kelpie-claude-plugin` reaches every terminal through `CLAUDE_CODE_PLUGIN_DIRS`, after the folders the user set. Its hooks run `kelpie-session report claude`, which finds its host through `KELPIE_SESSION_SOCKET` and `KELPIE_SESSION_TOOL`, both set by the host for its program. The host keeps one agent status per terminal, accepts reports only from processes whose controlling terminal is its own, and sends the status to the app on a control connection. Escape or Ctrl-C in the tab sets idle, and Return or a typed key ends a wait. `state` reports the `agent` of each terminal with `kind`, `state` (idle, running, waiting or done) and `since`. Agents show under their space in the sidebar and as an icon in their tab. A new agent needs an `AgentIntegration` in KelpieAgents, a bundled folder, an entry in `AgentIntegrations.all` and an `AgentLook`.

Resume: each report also carries the agent's `folder`, from `CLAUDE_PROJECT_DIR`, and its `options`, the flags of the agent process read with `KERN_PROCARGS2`, without the session choice and the prompt. A print run (`-p`) has no options and is not resumed. The app saves the agent of each tab as `agent` in the layout, at once when its session changes. A lost host keeps that point, and an agent that ends clears it. On launch, a tab whose host is gone and that has a saved agent runs `'claude' <options> '--resume' <id>` in that folder, then `exec` of the login shell, so quitting the agent keeps the tab. The flag tables in `ClaudeCode` follow `claude --help`; `KELPIE_LIVE_CLAUDE=1` runs the test that checks them against the installed claude.

Worktrees: `invoke worktree.create [project=N] name=TEXT` adds a worktree at `<root>/<project name>/<folder>` on a new branch that starts at the commit of `main`, or `master` if there is no `main`, with no upstream and no fetch. It selects the worktree and opens a terminal in it. The branch is the name as typed, with runs of whitespace as `-`. The folder is the name in lowercase, and other characters become `-`. A name git cannot use as a branch, or an existing branch, fails before any folder is made. The root is `~/kelpie/workspaces`, or `KELPIE_WORKSPACES`, which `scripts/run.sh` forwards and `make smoke` sets to a temporary folder. Hooks and LFS can make a checkout slower than the 5 s reply timeout, so pass `--timeout 60`. Each worktree is a space. `state` reports `worktrees`, `selectedWorktree`, and the `worktree` of terminals and layouts. For a worktree space, `project` is the owner. Git owns the list. Kelpie reads it on launch, when the window becomes key, and on `project.add`, `space.select`, `worktree.create` and `worktree.delete`.

Deleting a worktree: `invoke worktree.delete worktree=/abs/path [branches="a b"] [force=true]` ends the worktree's terminals, removes its folder with git and deletes its local branches, as Delete Worktree… in the row's context menu does after a confirmation. Its branches are the local branches its HEAD reflog checked out, except `main` or `master` and branches checked out in another worktree. Without `branches` it deletes all of them. A branch is merged when merging it into `main`, or `origin/main` from the last fetch, would change no file, so squash merges count. Without `force=true` the command fails and changes nothing when the folder has uncommitted changes, a deleted branch is not merged, or a detached HEAD holds commits that no surviving branch holds and main lacks. The base, a worktree that holds a project folder and a locked worktree are never deleted. A row that git no longer lists only loses its terminals. Remote branches are never touched. Pass `--timeout 60`. From the start of the command until its row goes, the row is dimmed, reads Deleting… with a spinner, and takes no clicks, keys or menu. A selected worktree hands the selection to its project at once, and `space.select`, `terminal.select`, Back and Forward refuse it. `state` reports `isDeleting` on each worktree.

Pull requests: each branch row shows the status of its GitHub pull request below the folder name, with PRMaster's glyphs and colours. Kelpie asks `gh api graphql` with the login environment of the terminals, so gh must be installed and signed in, and only an `origin` on github.com is asked. It asks after every worktree refresh and every 60 s while the app is active and the window visible, and the same branches at most every 15 s. `invoke pullRequest.open [space=scratchpad|N|/abs/worktree] [check=ID | thread=ID | comment=ID [link=URL]]` opens the pull request of a space, or of the selected one, in the browser. With `check` it opens the check's CI page when that is https and its GitHub page otherwise, with `thread` or `comment` the comment on github.com, and with `link` that web link only if the comment's markdown holds it. The IDs come from the shown section, so the socket never opens a URL it was given. `state` reports `pullRequest` with `number`, `title`, `url`, `status`, `repository`, `baseBranch`, `author`, `reviewDecision`, `additions`, `deletions` and `checks` on each worktree that has one. Resting the pointer on the glyph for 250 ms shows a card with these details beside it. The card stays while the pointer moves into it and closes 150 ms after the pointer leaves both. Space on a focused branch row and `invoke pullRequest.preview [space=scratchpad|N|/abs/worktree]` toggle the card. A selection change or the sidebar losing the keys closes a card opened that way. `state` reports `pullRequestCard` on the window, with its `window`, `space`, `number` and `isPinned`, and `screenshot --window N` renders it. Without gh, signed out or on another host, rows show no glyph and the log says why once. `KELPIE_LIVE_GITHUB=1` runs the live test in `GitHubPullRequestsTests`.

The inspector's Pull Request section shows the pull request of the selected space's current branch: its status, title and details at full width, then a checks summary with the worst outcome, the passed count over all, a bar per outcome and the time from the first start to the last end, the failing and running checks, with passed and skipped folded under the summary, the reviewers with their verdict and the ones still asked, the unresolved threads, and the comments. The Comments group lists the conversation comments and the text of each submitted review, newest first, with All, Humans and Bots tabs. A bot is a GitHub `Bot` or a login that ends in `-bot`, `_bot` or `[bot]`. Each card renders its markdown with Foundation's parser and `CommentMarkdown`: details fold, task boxes tick, tables and code scroll sideways, images show as links and never load, and only http and https links open, through `pullRequest.open comment=ID link=URL`. Avatars load only from `avatars.githubusercontent.com`. Hidden comments are left out. Checks whose names share the first word before a space, such as `ci/circleci: install` and `ci/circleci: tests`, show as one collapsed group with its worst outcome, passed over all, its time, and each check without that word. A group with a failing or running check stays in view. Its rows leave out a source or summary that all of them share, and keep Required. GraphQL keeps only the last post of a commit status, such as a CircleCI job, so the adapter reads the start of a finished status from `gh api repos/{owner}/{repo}/commits/{sha}/statuses`, the pending post before its final one. It asks again only when a finished status has a new end. It asks for them with a second query per pull request, only while the section, the window and the app are shown and active, after the same pull request has stayed shown for 300 ms, and at most every 15 s per pull request. A failed refresh keeps the last result and says why. Without a pull request the section says why: `scratchpad`, `noBranch`, `looking` before the sidebar has asked about the branch, `noPullRequest`, which also covers an origin outside github.com, or `unavailable` with gh's error. `state` reports `pullRequestPanel` on the window while the section shows, with `space`, `absence` and `message`, or `id`, `number`, `isLoading`, `problem` and the `activity` with check, thread and comment IDs, the comment bodies, `hasMoreComments` and `emoji`.

Source control: the inspector's Source Control section lists the selected space's work against where its branch left `main`, or `master`, or their `origin/` copy when that holds more of the branch: the uncommitted changes, staged, unstaged and untracked together, the commits from the merge base to HEAD, newest first, and every file the whole branch changed. Each file shows a status letter, its folder, its line counts and a bar. Lists stop at 500 files and 200 commits with a count of the rest. Without a main branch it lists only uncommitted changes, and a rebase, merge, cherry-pick, revert or bisect in progress shows a banner. A click on a file runs `diff.open` as a preview, a double click opens it to stay, and the context menu opens the file. `state` reports `sourceControlPanel` on the window while the section shows, with `space`, `absence` and `message`, or `branch`, `base`, `head`, `problem`, `operation`, `uncommitted`, `commits`, `moreCommits` and `branchFiles`. Kelpie reads the section's space, and every space with a diff tab, at once and then after each change under the worktree or in its own git folder, 500 ms after the first event, and after an agent there goes idle or done. Writes that git ignores cost no read. A failed read keeps the last lists and says why.

Diffs: `invoke diff.open path=/abs/file scope=uncommitted|branch|commit [commit=SHA] [preview=true|false]` shows a read-only diff of the file, in the worktree that holds it or the base checkout of its project. The tab opens in the review pane: the pane of the preview, else of any diff tab, else a new pane right of the focused one, and the keys stay where they are. A preview tab, with an italic title, shows the next file opened as a preview, and the same location again selects its tab. `invoke diff.keep [terminal=N]` keeps a preview, and `invoke diff.next [terminal=N]` and `invoke diff.previous [terminal=N]` walk the files of the tab's scope in the same tab, as the buttons in its header do. The diff colours both files whole with the editor's tree-sitter grammars and paints added and removed rows across the full width. Uncommitted and branch diffs reload after each read of their space, and a commit that a rebase removed says so. The layout file keeps a diff tab as a document of kind `diff` at a `diff:/root?file=…&scope=…` location, restored while its folder exists. `bin/kelpie text --terminal N` returns its patch, and `documents` in `state` reports `isPreview`. A file tab marks in its gutter the lines its branch added, changed or removed since the merge base, from `git diff --no-index -U0` with the buffer on stdin, 300 ms after typing stops, and a click on a mark shows the old lines.

Panes: each space holds a tree of panes, and each pane holds tabs. `invoke pane.split direction=right|down|left|up [pane=P] [terminal=N | launch arguments]`, `invoke terminal.move terminal=N pane=P [index=K]`, `invoke pane.focus direction=left|right|up|down|previous|next`, `invoke pane.resize direction=… [pane=P] [amount=points | ratio=0.1…0.9]`, `invoke pane.equalize` and `invoke pane.zoom [pane=P]`. `terminal.new` takes `pane=P`, and `terminal.select` takes `direction=previous|next`. `state` reports `layouts`, one per space, and the `pane` of each terminal.

| Exit | Meaning | Next step |
|---|---|---|
| 1 | The app returned a failure | Read the message |
| 2 | App not reachable | `make run` |
| 3 | Timeout, main thread likely blocked | `scripts/debug.sh sample` |
| 4 | Garbled or missing reply | Rebuild with `make run` so app and CLI match |
| 5 | Could not write the screenshot file | Check the path |
| 64 | Usage error | `bin/kelpie <subcommand> --help` |

## Verifying a UI change

1. `make run`
2. Drive it with `bin/kelpie invoke …` and inspect with `bin/kelpie state`.
3. `bin/kelpie screenshot build/check/shot.png`, then Read the PNG.
4. Before committing, run the tests that cover the change, as Choosing tests says.

`bin/kelpie screenshot` gets the pixels of the window from ScreenCaptureKit through `SCShareableContent.currentProcess`, so it shows Liquid Glass, vibrancy and the Metal terminals without a Screen Recording permission, also when other windows cover Kelpie. A copy that `open -g` keeps in the background shows the inactive look, with grey window buttons. Read terminal text with `bin/kelpie text`.

## Choosing tests

Run only the tests that cover the change. Never run the whole suite for a small change.

- `make test FILTER=<regex>` runs the suites of the changed types, for example `make test FILTER='WorktreeNameFieldTests|GitWorktreesTests'`. Run all of `make test` only for a change in KelpieCore types that many modules use.
- `make lint` before each commit.
- `make smoke` takes about a minute. Run it only when the change alters what only the running app shows: launch, quit and relaunch, sessions, the socket, or a command that the smoke checks and no unit test covers. Run it once when the work is done, not after each edit.
- `make check` runs all of them. Run it only when the user asks.

Never take the focus from the user. `scripts/run.sh` opens the app with `open -g`, and the app never activates itself. Do not activate it with lldb, `osascript` or a plain `open` without asking first.

## Debugging

```
scripts/logs.sh [--last 5m | --follow]        os_log of this checkout's app; run --follow in the background
scripts/debug.sh bt                           lldb backtrace of all threads, then detach
scripts/debug.sh sample [seconds]             sample the process, for hangs and exit-3 timeouts
scripts/crash.sh [--since EPOCH] [--wait N]   summary of the newest Kelpie crash report
```

`scripts/debug.sh` needs `sudo DevToolsSecurity -enable` once per machine. All scripts print JSON errors and exit 64 on bad arguments.

## Architecture

- `App/` is the thin app target. `KelpieApp` is a SwiftUI App with only a Settings scene plus menu commands. `AppDelegate` is the composition root and owns graceful quit.
- `Packages/KelpieKit` holds everything else:
  - `KelpieCore` is the domain: `CommandRegistry`, `AppSnapshot`, `Workspace`, `PaneLayout` with its tree rules and geometry, the setting catalog `BuiltInSettings`, `SettingValues` and `SettingsSearch`, the ports `AppStateReporting`, `WindowCapturing`, `TerminalHosting`, `ProjectStoring`, `WorktreeManaging`, `SettingsStoring` and `TerminalConfiguring`, and `Log`. It never imports AppKit or SwiftUI.
  - `KelpieControl` holds the wire format, `SocketPath`, the POSIX `ControlServer` and `ControlClient`, and `ControlResponder`.
  - `KelpieTerminal` is the only module that imports GhosttyKit: `GhosttyRuntime`, `GhosttyTerminals`, the ported `SurfaceView` and `LoginEnvironment`.
  - `KelpieStore` holds `ProjectFile` and `SettingsFile`, the JSON adapters for `ProjectStoring` and `SettingsStoring`.
  - `KelpieGit` holds `GitWorktrees`, the git adapter for `WorktreeManaging`. It runs `/usr/bin/env git` with the login environment of the terminals, so hooks and git-lfs find their tools.
  - `KelpieUI` holds `MainWindow`, which owns the one AppKit window hosting SwiftUI and implements the ports `AppStateReporting`, `WindowCapturing` and `TerminalHosting`, plus views and menu commands. `SettingsWindow` owns the settings window and `SettingsModel`, and `AppWindows` reports both windows to the socket.
  - `KelpieCLI` is the `kelpie` executable.
- Ports live in KelpieCore, adapters in KelpieUI, KelpieControl, KelpieStore and KelpieGit, and wiring only in `AppDelegate`.

Every user action is a command in `CommandRegistry`. Menus, shortcuts and the socket all call `registry.run`, so never add a second path for the same action. A new command needs a descriptor in `KelpieCore/Commands/BuiltInCommands.swift`, a handler in `KelpieUI/Commands/AppCommands.swift`, and a menu entry in `RegistryCommands` if it belongs in a menu.

## Conventions

- Swift 6 language mode with strict concurrency. UI, registry and responder are `@MainActor`.
- Test first with Swift Testing. No mocks of behaviour. Transport tests use real sockets under `/tmp`.
- Log through `Log.<category>`. Mark interpolations `privacy: .public` only when they hold no secrets, and never log command argument values.
- Commits use gitmoji with a space and the story id, for example `:sparkles: add worktree list (#abcd)`.

## Gotchas

- macOS ships GNU Make 3.81, which ignores `.SHELLFLAGS`. Put `set -o pipefail;` inside piped recipes.
- zsh has a builtin `log`. Use `/usr/bin/log` in ad-hoc commands.
- `NSApp.terminate` runs a nested run loop until `applicationShouldTerminate` replies, and blocks the main queue when called from a main-queue job. The quit reply therefore goes through `CFRunLoopPerformBlock`, and `app.quit` defers `terminate` so its socket reply is written first.
- `NSHostingController` title bridging did not update the window title, so `MainWindow` sets the title and the subtitle itself from `WindowTitle`. `state`, smoke, the Window menu and Mission Control read the title.
- In the title row, AppKit moves the window from any view whose `mouseDownCanMoveWindow` is true. Strip hosts, dividers and terminal surfaces return false, so a tab drag moves the tab and a terminal drag selects text. `WindowDragView` behind the tabs drags and zooms by hand. That alone is not enough. The window server moves the window from any title bar area that no view reports through `_opaqueRectForWindowMoveWhenInTitlebar`, and only controls and opaque views report it. `WindowDragView` and `DividerView` are therefore `NSControl`s. Read the value with `valueForKey:` in lldb or a test.
- `WindowChrome` adds an empty unified toolbar. Without one, AppKit puts the window buttons 9 pt from the corner, on the edge of the floating sidebar. With it they sit inside the sidebar, as in Finder. The toolbar is icon only, so the title bar is 52 pt and centred on the buttons. With labels it is 66 pt. The compact style makes it 40 pt but puts the buttons outside the sidebar glass.
- Tabs sit 6 pt above the bottom of their strip. A top row strip leaves the same 6 pt above them, under the line that `MainView` draws below the title bar, and a strip below a split is shorter by half the pane gap.
- `WindowChrome` turns off scene bridging. With `.toolbars`, SwiftUI resets `titleVisibility` on any preference change, so the title and the toolbar must stay with AppKit.
- Strip hosts sit under the hidden title bar and set `safeAreaRegions = []`. Without it, SwiftUI pushes the tabs down into the terminal.
- `NSToolbarItem.validate()` enables any item whose target takes its action, whatever `autovalidates` says. `WindowToolbar` answers `validateToolbarItem` from the history, so the arrows stay dimmed when they must.
- SwiftUI refreshes the disabled state of a command only when its menu opens, and a key equivalent uses the old state. A disabled Go item kept ⌃⌘[ dead, so Back and Forward stay enabled and do nothing at either end.
- An `NSEvent` made from a new `CGEvent` has window number 0. To send a side button with lldb, make a mouse event for the window, copy its `CGEvent`, set `kCGMouseEventButtonNumber`, and convert it back.
- `make run` without `KELPIE_WORKSPACES` creates worktrees in the real `~/kelpie/workspaces`. Set it to a temporary folder for experiments.
- SwiftUI writes the sidebar's `NSSplitViewItem` limits from `navigationSplitViewColumnWidth` on every update, so limits set on the item are lost. `SidebarSplit` only reads the width after a drag. lldb stops on an exception inside `setPosition:ofDividerAt:`, so test a drag in the running app with mouse events.
- SwiftUI's inspector writes its `isPresented` binding when its animation ends, so a toggle during the animation is lost and the panel stays as the first toggle left it. The model still matches the panel. `make smoke` waits after each change.
- An `NSToolbarItemGroup` in `.selectOne` mode cannot clear its selection, and a hidden inspector must highlight no section. The section group is `.selectAny`, `WindowToolbar` keeps at most one segment selected, and a click is the one segment that flipped.
- The sidebar is our own `ScrollView` and `VStack`, not a `List`. On macOS 26 a `List` does not animate inserted or removed rows. `SidebarRow.rows` builds one flat list with stable IDs for transitions, scrolling and keyboard stops.
- `TerminalStack` gives the keys to the focused terminal when it changes. It does not when the sidebar has focus and the space changed, so arrow keys stay in the sidebar.
- To give the keys back from the sidebar, make the terminal first responder and let SwiftUI follow. Writing `isFocused = false` resigns the terminal too, and the window keeps the keys.
- A sidebar focus request during the hide animation lands, then the collapse takes it away. `make smoke` waits after a hide. Showing the sidebar without animation is worse: the finished hide hides it again.
- SwiftUI builds no accessibility tree without an assistive client, so tests cannot read the sidebar's VoiceOver contract. Check it with VoiceOver or Accessibility Inspector.
- Drive keys and clicks in the running app with lldb: `@import AppKit`, then `sendEvent:` a `keyEventWithType:` or `mouseEventWithType:` event to `[NSApp windowWithWindowNumber:N]`. Read the first responder class the same way.
- `MainWindow.swift` is at the SwiftLint type and file length limits. Put new behaviour in an extension or a helper type, as `MainWindow+State.swift` and `WorktreeTasks` do.
- macOS reopens Kelpie at login without the variables of `scripts/run.sh`. Before `CheckoutEnvironment`, that launch read `layout-debug.json` and showed no tabs.
- `KERN_PROCARGS2` returns no environment for macOS platform binaries such as `/bin/sh` or `/bin/sleep`, only their argv. Claude is a third-party binary. Tests that read an environment use the built helper.
- The hook folder and `PWD` of a Claude hook follow a `cd` in the Bash tool; `CLAUDE_PROJECT_DIR` stays the folder where Claude started, or the worktree of `claude -w`. `claude --resume <id>` from another folder finds the session but works in that other folder.
- Debug ad-hoc signatures carry `get-task-allow` but not the hardened-runtime flag. Recheck this when release signing lands.
- xcodebuild exits 70 until `sudo xcodebuild -runFirstLaunch` has run on the machine.
- Ghostty's own crash handler catches crashes, so `scripts/crash.sh` finds nothing. Files land in `~/.local/state/ghostty/crash/`. Attach lldb for a backtrace.
- C callbacks for Ghostty must be built outside `@MainActor` code, or Swift 6 traps when Ghostty calls them from its renderer thread.
- Ghostty starts commands through `/usr/bin/login`, which always exits 0. `ExitReporting` sends the real status as OSC 133;D.
- Ghostty never moves a surface view between windows. `TerminalStack` keeps every surface view as its direct subview, sets pane frames from `PaneLayout.frames(in:)` and hides inactive tabs, so a split never reparents a surface. `SurfaceView` sets occlusion from `viewDidHide`.
- `NSWindow(contentViewController:)` builds the SwiftUI body inside `MainWindow.init`, before `model.window` is set. Views call `WorkspaceModel` methods, never closures stored on the model, or a button keeps a stale action.
- SwiftFormat removes `self.` inside `Logger` interpolations, and Swift 6 then fails to compile. Read the property into a local first.
- Terminals get an empty `KELPIE_SOCKET`, `KELPIE_PROJECTS`, `KELPIE_WORKSPACES`, `KELPIE_SESSIONS`, `KELPIE_LAYOUT` and `KELPIE_SETTINGS`. Still, `make run`, `make stop` and `make clean` from a Kelpie terminal of the same checkout stop the host app, and `scripts/end-sessions.sh` there ends all its sessions, this agent included, because an empty `KELPIE_SESSIONS` falls back to the folder of the checkout. The user runs Kelpie from this checkout, so ask before you run them. `make smoke` runs a copy on its own socket and leaves the host app alone.
- `make smoke` relaunches the app three times and leaves no hosts behind, because its trap runs `scripts/end-sessions.sh` on the temporary `KELPIE_SESSIONS`. A Unix socket path is limited to 103 bytes, so that folder and the test fixtures live under `/tmp`, never under the long temporary folders of Foundation.
- The relay reports a program exit as OSC 133;D with the code, and a lost host as "session ended" with no code. `GhosttyTerminals` takes a tab's exit code only from that OSC, so a lost session keeps its tab for the next launch while an exited program drops it.
- A kqueue read on a pty master stays ready at EOF. The host leaves the device when the other side is gone, or it spins at 100% CPU.
- `kevent` with `EVFILT_PROC` fails for a child that already exited, so the host checks `waitpid` with `WNOHANG` right after it registers the watch.
- The pull request card is a child `NSPanel` that cannot become key, so the terminal keeps the keys while it shows. SwiftUI hover may not fire in a window that is never key, so the panel tracks the pointer with an `.activeAlways` tracking area. Mouse moves sent with lldb do not drive tracking areas, so check the glyph hover by hand.
- Parallel tests that call `NSEvent(cgEvent:)` race the lazy setup of HIToolbox and abort the test process with a heap error. Keep such suites on the main actor.
- `GitProcess.run` stops waiting for the exit when its task is cancelled and returns status -1, which reads as "gh failed". A request that a later `sync()` could cancel must run in a task of its own, as `PullRequestTasks.requestActivity` does.
- Source control reads never write the real index. `--no-optional-locks` keeps `status` from refreshing it, but `git diff` still did now and then, which retriggers the watcher and races the agent's `git add`. Every read works on a copy of the index through `GIT_INDEX_FILE`. The copy writes the bytes, because FSEvents reports an APFS clone as a change to the real index, and keeps the index's date, because git checks by content only entries as new as the index, and a newer copy hid a same-size edit made in the second of the last commit.
- `git check-ignore` refuses `--literal-pathspecs`, which every other source control read passes.
- gh exits 1 when GitHub answers with `errors` beside its `data`. The activity query reads stdout anyway, and the sidebar query treats it as a failure.
- Pass `gh api` variables with `-f`. `-F` reads `@file` and turns `123` or `true` into other types, so a branch name would change type. gh exits 4 when signed out.
- `ImageRenderer` draws neither a `ScrollView` nor an AppKit-backed `Button` on macOS, so an offscreen render of the sidebar is blank or shows placeholders. Render the row views on their own.
- Foundation's `Process` puts its child in a new process group, so a `setsid` in that child fails. Spawn the host with `posix_spawn` and `POSIX_SPAWN_SETSID`, as the relay and the test fixtures do.
- The host gets `EVFILT_PROC` events for its child and for the agent it watches, so it dispatches on `event.ident`. A watch on a process that is already gone gets no event, so the host checks with `kill(pid, 0)` after it registers.
- Claude Code runs no Stop hook after an interrupt, and no `idle_prompt` came within five minutes. It also turns on the kitty keyboard mode, so Escape reaches the host as `ESC [ 27 u`. `AgentKey` reads the plain, kitty and modifyOtherKeys forms.
- A Kelpie launched from a Claude Code session passes `CLAUDE_CODE_CHILD_SESSION` and other markers to its terminals, and Claude there turns transcript saving off. Launch it from a plain shell when you test agents.
- Typing with a control client through a session socket is not relay input, so it never triggers the agent input rule. Send real key events with lldb, after `activateIgnoringOtherApps:` and `makeKeyAndOrderFront:`, or the first event only activates the window.
- A `font-family` line in a later Ghostty file adds a fallback font instead of replacing the family. The generated settings file writes `font-family = ""` first.
- Ghostty binds ⌘, to open its own config file and ⌘⇧, to reload it. `kelpie.ghostty` unbinds both, or ⌘, never reaches the Settings menu item from a terminal.
- Ghostty answers `ghostty_app_set_color_scheme` and `ghostty_surface_set_color_scheme` with a soft `reload_config` action, and recolours nothing until the host updates the config again. `GhosttyRuntime` serves it with the current config and routes it by the app pointer, because tests run several runtimes at once.
- Ghostty reads `GHOSTTY_RESOURCES_DIR` once in `ghostty_init`. The app finds its themes through the bundled terminfo, but `swift test` has no bundle, so `make test` exports the variable. A bare `swift test` fails the named theme loads.
- Ghostty loads a theme first and applies the config over it, so a `background` or `palette` line in the user's Ghostty config beats any Kelpie theme. `ghostty_config_get` cannot read `theme` or `cursor-color`.
- Tree-sitter and Neovim let the last matching pattern of a highlight query win, and most bundled queries rely on it. The Go and JSON queries put their specific patterns first, so `Grammar.firstPatternWins` lists them. The SQL query comes from Neovim and wrote `%d` in `#match?`, which our copy replaces with `[0-9]`.
- The Makefile compiles all C code with `-O2` in debug builds: `GCC_OPTIMIZATION_LEVEL=2` for xcodebuild, which reaches the package targets, and `-Xcc -O2` for `swift test`. At `-O0` a full tree-sitter parse of a 500 KB Swift file takes 300 ms instead of 96 ms. A build from Xcode itself or a bare `swift test` has no such flag. Step through tree-sitter or KelpiePTY in lldb with a build without them.
