# Kelpie

Native macOS ADE (agentic development environment) in Swift 6, SwiftUI and AppKit. macOS 26 or later, Xcode 27.

## Commands

```
make bootstrap   install xcodegen, xcbeautify, swiftlint, swiftformat; checks Xcode 27 and its first-launch setup
make test        swift test on Packages/KelpieKit, no app needed
make run         build, launch this checkout's app, return once it answers; prints the ping JSON
make stop        quit this checkout's app: app.quit, then TERM, then KILL
make smoke       end to end: launch, state, window.new, screenshot, quit
make lint        swiftformat --lint and swiftlint --strict
make format      apply swiftformat
make check       test, lint, smoke; run before every commit
make clean       stop, then delete build/, the generated project and .build
```

`Kelpie.xcodeproj` is generated from `project.yml` by XcodeGen and is gitignored. Edit `project.yml`, never the project.

## Driving the running app

`bin/kelpie` talks to this checkout's app over a Unix socket. The path comes from `scripts/socket-path.sh` and reaches the app as `KELPIE_SOCKET`, so worktrees never touch each other's app. Results are one JSON line on stdout. Errors are JSON on stderr.

```
bin/kelpie ping                              version, pid, bundlePath
bin/kelpie state                             visible windows: number, title, isKey, frame
bin/kelpie commands                          registered command ids and titles
bin/kelpie invoke window.new [key=value ...] run a command exactly as its menu item would
bin/kelpie screenshot out.png [--window N]   in-process PNG render, no permission needed
```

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
4. `make check` before committing.

In-process screenshots render Liquid Glass, vibrancy and Metal-backed views flat or blank. For real pixels run `scripts/screenshot.sh build/check/real.png`. It needs Screen Recording permission for the terminal app, which is Orca here. If it fails, ask the user to check materials and glass by eye.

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
  - `KelpieCore` is the domain: `CommandRegistry`, `AppSnapshot`, the ports `AppStateReporting` and `WindowCapturing`, and `Log`. It never imports AppKit or SwiftUI.
  - `KelpieControl` holds the wire format, `SocketPath`, the POSIX `ControlServer` and `ControlClient`, and `ControlResponder`.
  - `KelpieUI` holds `MainWindows`, which owns the AppKit windows hosting SwiftUI and implements both ports, plus views and menu commands.
  - `KelpieCLI` is the `kelpie` executable.
- Ports live in KelpieCore, adapters in KelpieUI and KelpieControl, and wiring only in `AppDelegate`.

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
- `NSHostingController` title bridging did not update the window title, so `MainWindows` sets titles itself.
- Debug ad-hoc signatures carry `get-task-allow` but not the hardened-runtime flag. Recheck this when release signing lands.
- xcodebuild exits 70 until `sudo xcodebuild -runFirstLaunch` has run on the machine.
