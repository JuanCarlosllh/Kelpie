# Orchestrator

The orchestrator is one Claude Code session for the whole app, which starts workers and talks to them on the user's behalf, as `.scratch/orchestrator/spec.md` describes. Terms follow `GLOSSARY.md`.

Space: the orchestrator is a space of its own, `Space.orchestrator`, with panes, tabs, history and a saved layout like any other space. It belongs to no project. Its row sits in the sidebar between the Control Panel row and the Scratchpad, and the window title reads Orchestrator. `invoke space.select space=orchestrator` selects it, as a click on the row, Up and Down in the sidebar, and Back and Forward to one of its tabs do. The projects file keeps the selection as `isOrchestratorSelected`, and the layout file keeps the space as kind `orchestrator`. The inspector shows its folder in Files, and Source Control, Pull Request and Issue say that the Orchestrator has none, with the absence `orchestrator` in `state`.

Start: selecting the space starts the orchestrator when the space holds no terminal. A click on the row while it is selected and empty starts it too, and so does a launch that restores the space selected and empty. Otherwise the space shows the same session. Kelpie first writes the folder's Claude Code settings, then opens a terminal in the folder that runs:

```
'claude' '--plugin-dir' '<Resources>/kelpie-orchestrator-plugin' \
  '--plugin-dir' '<folder>/.kelpie/workflows-plugin' \
  '--append-system-prompt-file' '<Resources>/kelpie-orchestrator-plugin/system-prompt.md' \
  '--disallowedTools' 'Edit,MultiEdit,Write,NotebookEdit'; exec <login shell>
```

The login shell takes the tab when Claude Code quits, as on resume. `terminal.new` in the space starts a plain shell in the folder.

New session: `invoke orchestrator.new [force=true]`, and File > New Orchestrator Session, end the orchestrator's terminals and start a fresh conversation in a new one, then select the space. Without `force=true` the command fails while Claude Code or a program runs there, and the menu asks first. The workers stay, because they belong to the orchestrator role, so the new conversation finds them with `kelpie worker list`.

Resume: the hooks of Kelpie's own plugin report the flags, and `ClaudeCode` keeps all of them in its flag tables, so a relaunch runs `'claude' <the same flags> '--resume' <id>` through the resume of [sessions-and-agents.md](sessions-and-agents.md). `--append-system-prompt-file` and `--system-prompt-file` are missing from `claude --help` 2.1.322 but take a value, so the tables list them by hand.

Plugin: `Agents/kelpie-orchestrator-plugin` is bundled in `Contents/Resources`. It holds `system-prompt.md`, which also tells the orchestrator to write to the user only when it needs them, raised an approval, has a pull request link, finished a task or hit a failure it cannot handle, to handle routine worker events in silence because the activity records them, and to name a worker by its issue key or branch so the conversation can link it, and the `kelpie` skill in `skills/kelpie/SKILL.md`, which documents the orchestration commands. It has no hooks. Only the orchestrator loads it, through `--plugin-dir`. Every terminal, the orchestrator's included, keeps Kelpie's hook plugin through `CLAUDE_CODE_PLUGIN_DIRS`. A ticket that adds an orchestration command documents it in the skill. After a compaction Claude Code gives back only the first 5,000 tokens of a loaded skill, so the skill opens with `kelpie wait` and its events and must stay below that size.

Workflows: a workflow is a skill that the user writes for the orchestrator, as `docs/adr/0001` decides. Each one is a folder with a `SKILL.md` in the workflows folder, and Kelpie bundles none. The workflows folder is `KELPIE_WORKFLOWS`, else `~/Library/Application Support/Kelpie/workflows`. It is one folder for every build, variant and checkout, because workflows are the user's writing and not the state of one app, so `scripts/run.sh` and `CheckoutEnvironment` do not set it, and `make smoke` uses a temporary folder. Kelpie creates the folder at launch, on each start of the orchestrator, and when the folder is listed or shown. It also writes a plugin of its own in `<folder>/.kelpie/workflows-plugin`, named `workflows`, whose `skills` is a symlink to the workflows folder by its full path, and the orchestrator loads it with a second `--plugin-dir`. Only the orchestrator gets that flag, so no worker and no other terminal sees the workflows. Claude Code reads the plugin's skills when a session starts or resumes, so a workflow added later reaches a resumed orchestrator too, which a run of Claude Code 2.1.322 confirmed. Claude Code names a plugin's skill by its folder, whatever the `name` of its front matter says, so the orchestrator loads `review-loop/SKILL.md` of the workflows folder as `workflows:review-loop`. An orchestrator that started before Kelpie had workflows lacks the flag in its saved options, and `orchestrator.new` gives it one.

```
bin/kelpie invoke worker.workflows
bin/kelpie workflows
bin/kelpie invoke orchestrator.showWorkflows
```

`worker.workflows` is an orchestration command. It answers each workflow in the order of its folder name, with `name`, the folder's name, and `description`, read from the front matter of its `SKILL.md` and missing when the front matter lacks it, is not closed, or is empty. `Workflow` in KelpieCore reads a plain, quoted, folded or literal description and nothing else of the file, and a folder without a `SKILL.md` is no workflow. `orchestrator.showWorkflows` is the Show Workflows in Finder button in Settings > Orchestrator, which opens the folder in Finder and so brings Finder to the front. It is not an orchestration command.

An example workflow, which drives the team's slash commands in a worker and asks the user to approve the plan. Save it as `plan-work-review/SKILL.md` in the workflows folder and replace the slash commands with your own:

````markdown
---
name: plan-work-review
description: Takes a Jira issue to an open pull request in one worker, through /plan-issue, /implement and /review-branch, with the user's approval after the plan.
---

# Plan, work, review

Follow this workflow when the user hands you a Jira issue to deliver. Keep one `kelpie wait` running in the background throughout, as the kelpie skill says.

1. **Plan.** Start the worker and record the step:
   kelpie worker start --project <project> --issue <KEY> --workflow plan-work-review --prompt '/plan-issue <KEY>'
   kelpie worker step <N> plan
2. **Ask for approval.** On `turn-finished terminal=<N>` in the plan step, read the plan with `kelpie worker show <N>`. Summarise it in a few lines and run `kelpie worker approve <N> --summary -` with the summary on standard input. Send the worker nothing until the user decides.
3. **On the decision.** On `approval terminal=<N> decision=granted`, run `kelpie worker step <N> work` and `kelpie worker send <N> --text '/implement'`, adding the user's note when there is one. On `decision=refused`, send `/plan-issue <KEY>` with the note as what to change, stay in the plan step, and ask again at step 2.
4. **Review.** On `turn-finished` in the work step, run `kelpie worker step <N> review` and `kelpie worker send <N> --text '/review-branch'`.
5. **Fix or finish.** On `turn-finished` in the review step, read the findings with `kelpie worker show <N>`. When the review found problems, go back to the work step and send the worker the findings to fix. Otherwise run `kelpie worker step <N> pull request` and send `Push the branch and open a draft pull request with gh pr create.`
6. **Report.** When the pull request is open, tell the user its link. Never merge it or close it.
7. **Clean up.** On `merged terminal=<N>`, run `kelpie worker remove <N>` only when the issue needs no other pull request and `kelpie worker list` shows the checks as `success`. When it refuses, tell the user what it says is left.

Answer a worker's question only when the plan already decides it. Permission prompts are always the user's.
````

Folder: `KELPIE_ORCHESTRATOR`, which `scripts/run.sh` sets to `<socket without .sock>-orchestrator` for each checkout and `CheckoutEnvironment` derives the same way. Without it the folder is `~/Library/Application Support/Kelpie/orchestrator-<variant>`. `make smoke` uses a temporary folder. Kelpie owns `<folder>/.claude/settings.json` and rewrites it whole on each start:

```json
{
  "permissions": { "allow": ["Bash(kelpie)", "Bash(kelpie *)"], "deny": ["Bash(kelpie *--socket*)"] },
  "hooks": {
    "SessionStart": [
      { "matcher": "compact", "hooks": [{ "type": "command", "command": "printf … ; kelpie worker list || …" }] },
      { "matcher": "startup|resume", "hooks": [{ "type": "command", "command": "printf …" }] }
    ],
    "Stop": [{ "hooks": [{ "type": "command", "command": "kelpie hook stop 2>/dev/null || true" }] }]
  },
  "sandbox": {
    "enabled": true,
    "failIfUnavailable": true,
    "allowUnsandboxedCommands": false,
    "autoAllowBashIfSandboxed": false,
    "network": { "allowUnixSockets": ["<orchestrator socket>"] }
  }
}
```

The user's own settings for the orchestrator go in `settings.local.json` next to it.

Compaction: the `SessionStart` hook with the matcher `compact` runs each time Claude Code compacts the orchestrator's conversation, and Claude Code adds what it prints to the context. It prints the reminder lines of `OrchestratorFolder.afterCompaction`, then the output of `kelpie worker list`, or a line asking the orchestrator to run it when Kelpie does not answer. The reminder asks it to load the `kelpie` skill and each worker's workflow skill again, to keep one `kelpie wait` running and start one when unsure, and to ask the user about anything the summary dropped. Claude Code gives loaded skills back after a compaction from the newest within 25,000 tokens, so the `kelpie` skill, loaded first, is the first to be dropped. The system prompt says the same, and asks the orchestrator to keep its context lean. Hooks run outside Claude Code's sandbox, but the command is Kelpie's own, and `kelpie` reaches only `KELPIE_SOCKET`, the orchestrator's socket.

Listening: only a running `kelpie wait` wakes the orchestrator, and in its debug runs it ended turns without one, so worker events sat in the queue for minutes or hours. The `SessionStart` hook with the matcher `startup|resume` prints `OrchestratorFolder.atStart`, which asks it to load the `kelpie` skill and start a wait. The `Stop` hook runs `kelpie hook stop` at the end of every turn. It sends the `listening` request, which only the orchestrator's socket answers, with whether a wait runs and how many events are queued. `WorkerEvents` counts a wait that answered within the last 5 s as listening, since its exit is about to wake the orchestrator. While none listens, the hook asks again every 100 ms for 1.5 s, because a wait started just before the turn ended may still be connecting. Then it prints Claude Code's `{"decision":"block","reason":…}`, which keeps the turn going and tells the orchestrator to start a wait with `run_in_background`, and how many events the wait will print at once. The events stay in the queue, so the wait remains their one path. The hook lets the turn end when Claude Code sets `stop_hook_active`, because an earlier stop of the same turn was already held, and when Kelpie does not answer. `StopCheck` in KelpieCLI decides it. `kelpie hook` is left out of `kelpie --help`.

The sandbox is what keeps the orchestrator to its own socket. `kelpie` takes `--socket` and `KELPIE_SOCKET`, so without it the orchestrator could reach the main socket with no prompt, grant its own approvals or start workers past the cap. Claude Code's sandbox runs each Bash command under macOS Seatbelt, which refuses a connection to any Unix socket other than the listed one with "Operation not permitted", so `kelpie` exits 2. `allowUnsandboxedCommands: false` makes Claude Code ignore `dangerouslyDisableSandbox`, which the `kelpie` allow rules would otherwise approve with no prompt. `failIfUnavailable` stops Claude Code at start rather than running commands unsandboxed, and `autoAllowBashIfSandboxed: false` keeps the prompts for every command but `kelpie`. The deny rule only saves a wasted call: it misses a full path to the tool and a `KELPIE_SOCKET` assignment, which the sandbox still stops. Claude Code 2.1.322 with haiku confirmed each of these in a folder with this file and two sockets side by side. Commands that the user lists in `sandbox.excludedCommands`, and commands the user types after `!`, run outside the sandbox.

Socket: the orchestrator's socket is the control socket with `-orchestrator.sock` in place of `.sock`, from `SocketPath.orchestrator`. When that path passes the 103-byte limit, it moves to `/private/tmp/kelpie-<uid>/orchestrator-<hash>.sock`, where the hash is the first 8 hex digits of the SHA-1 of the control socket path. `AppDelegate` serves it with a second `ControlServer` before the restore, so a resumed orchestrator finds it at once, with an `OrchestratorResponder`. That responder answers `ping`, lists in `commands` only the commands of `CommandDescriptor.orchestration`, runs only those through the registry, and fails everything else with `orchestratorOnly`, `state`, `screenshot` and `text` included. Both sockets run a command through the same `CommandRegistry.respond(invoking:)`. A new orchestration command joins the list in `BuiltInCommands.swift`.

Tool: the app bundles the `kelpie` executable in `Contents/Helpers`, which `scripts/embed-cli.sh` builds and signs after each build. It cannot sit in `Contents/MacOS`, because on a case-insensitive volume it would be the app's own `Kelpie`. Every terminal of the orchestrator's space, on start and on restore, gets `KELPIE_SOCKET` set to the orchestrator's socket and `Contents/Helpers` first on its `PATH`, through the `orchestrator` field of `TerminalLaunch`. That field is apart from `environment`, which a socket can set and whose `KELPIE_*` values stay blanked. Every other terminal, the workers' included, keeps the blanked variables and has no `kelpie`.

Workers: a worker is a Claude Code agent in a new worktree of its own, which the orchestrator role owns. It is named by its terminal ID, as the Control Panel, `agent.answer` and `kelpie text` name its agent. `kelpie worker start` and `kelpie worker list` in the orchestrator's terminal, and these commands on either socket, start and list them:

```
bin/kelpie invoke --timeout 60 worker.start project=NAME|FOLDER|N name=TEXT|issue=LINK|KEY prompt=TEXT [model=M] [mode=MODE] [workflow=NAME]
bin/kelpie invoke worker.list
bin/kelpie worker start --project P (--name N | --issue I) --prompt TEXT|- [--model M] [--mode MODE] [--workflow NAME]
bin/kelpie worker list
```

`worker.start` takes the project by ID, name ignoring case, or folder, since the orchestrator's socket has no `state`. A name two projects share fails with their folders, and an unknown one with the list of projects. It makes the worktree as `worktree.create` does, from a name or a Jira issue, with the same errors, but leaves the selection alone. It then opens a terminal in the worktree's space that runs `'claude' ['--model' M] ['--permission-mode' MODE] '--' PROMPT` and then the login shell, so the prompt is Claude Code's starting prompt and a resume drops it. `KELPIE_ORCHESTRATOR_CLAUDE` replaces `claude` here too. `mode` takes `acceptEdits`, `auto`, `dontAsk`, `manual` or `plan`. `bypassPermissions`, and any argument whose name holds `dangerously`, `skip-permissions` or `bypass`, fail with "Kelpie never starts a worker that skips permissions". Unknown arguments fail too. Only the user can skip them, with `orchestrator.skip-worker-permissions` in Settings > Orchestrator, off by default. While it is on, each new worker runs `'claude' '--dangerously-skip-permissions' …`, and a resume keeps the flag. `settings.set` is not an orchestration command, so the orchestrator cannot turn it on. Turning it off leaves running workers as they are. `workflow` is free text that the worker's record keeps and the dashboard shows, since Kelpie does not parse workflows, as `docs/adr/0001` explains. `kelpie worker start --prompt -` reads the prompt from standard input without its final newline, and waits 60 s for the reply by default.

Cap: `orchestrator.max-workers` in Settings > Orchestrator, 1 to 20 and 4 by default, caps the workers the orchestrator owns. A start past it fails with "the orchestrator already owns N workers" before any worktree is made, and a start in flight holds its place, so two starts cannot take the last one. Lowering the cap keeps the running workers. There is no queue.

Ownership: `WorkerFile` keeps the owned workers in `KELPIE_WORKERS`, which `scripts/run.sh` sets to `<socket without .sock>-workers.json` and `CheckoutEnvironment` derives the same way, else `~/Library/Application Support/Kelpie/workers-<variant>.json`. Each record holds the terminal's session ID, the project folder, the worktree, the branch, the start time and the `workflow` when the start named one, then `step` once the orchestrator reported one, `approval` with its `summary` and `raised` time while one waits, and once a turn finished, `lastMessage` and `finished`. The session finds the terminal again after a relaunch renumbers the tabs. A worker leaves the list when its terminal ends, by a close, a project removal or a worktree deletion, when its agent ends while the terminal stays, by `/exit`, a crash or any other `SessionEnd`, and at launch when its terminal did not come back. `noteAgent` in `Orchestration` decides the agent's end: the host reports no agent after it had one. A lost host keeps its agent for a resume, and a relaunch starts with no agent, so neither ends a worker. `/clear` and `/resume` end one session and start the next in the same process, so Kelpie ignores their `SessionEnd` and the worker stays. While `worker.stop` ends the agent, the end raises `stopped` only. Ownership belongs to the orchestrator role, so a quit, a relaunch and a new orchestrator session keep it.

`worker.start` answers the new worker, and `worker.list` the owned workers in the order they started. Each has `terminal`, `project` (the project's name), `worktree`, `branch` (git's current branch, else the one it started on), `agent` (idle, running, waiting or done, missing until the agent reports), `since`, when the agent entered that state as ISO 8601 text, `workflow`, `step`, `lastMessageLine`, the first line of the last message that is not blank, and `approval`, the summary of the approval that waits for the user. A field without a value is missing. The socket sends them as an `answered` reply, which `kelpie invoke` prints as the bare value.

Agents: the orchestrator sees the state of every agent, as the spec says, and acts only on its own workers:

```
bin/kelpie invoke agent.list
bin/kelpie agents
```

`agent.list` is an orchestration command. It answers every terminal with an agent, in the order of the Control Panel's spaces and tabs, each with `terminal`, `project`, the project's name, or Orchestrator or Scratchpad, `branch` when the space has one, `agent`, `since` as ISO 8601 text, and `worker`, true for a worker the orchestrator owns. `AgentListing` in KelpieCore keeps only those fields, so no prompt or question text of any agent, worker or not, leaves through it. `agentListings` in `MainWindow+Workers` builds it.

Projects and clones: the orchestrator matches a task to a project by the project's remote, and only the user clones a repository it lacks:

```
bin/kelpie invoke project.list
bin/kelpie projects
bin/kelpie invoke project.requestClone url=URL reason=TEXT
bin/kelpie projects request-clone --url URL --reason TEXT
bin/kelpie invoke --timeout 600 project.clone url=URL
bin/kelpie invoke project.refuseClone url=URL
```

`project.list` and `project.requestClone` are orchestration commands. `project.list` answers every project in the user's order with `name`, `folder` and `remote`, the URL of `origin` that `git remote get-url` reads in 5 s, missing outside git or without one. `project.requestClone` needs a `url` and a `reason`, and keeps the request in `Orchestration` until the user decides. A second request for the same repository replaces the first. Requests live as long as the app process, so a relaunch drops them, and the orchestrator asks again after `restarted`. Each shows on the dashboard below its header as an orange box with the URL, the reason, Clone and Refuse. The oldest counts as an approval of the orchestrator's first terminal, so it adds one to the waiting badge and posts the approval notification.

`project.clone` and `project.refuseClone` are the box's buttons and stay off the orchestrator's socket, as `approval.grant` does. `project.clone` clones into the Projects folder of Settings > Orchestrator, `orchestrator.projects-folder`, where `~` is the home folder and a relative path counts as unset. The folder is the repository's name from the URL without `.git`. A folder that already holds a clone with the same remote is added without a clone, and any other folder fails. Kelpie adds the clone as a project, answers it as `project.list` does, drops the request and raises `clone decision=granted project=NAME url=URL`. A failure, such as an unset folder or a clone that git refuses, keeps the request and shows in red in the box, so the user can fix the cause and clone again. `project.refuseClone` raises `clone decision=refused url=URL`. A clone event carries no terminal. `CloneRequest` in KelpieCore accepts only https, ssh, scp-like `user@host:path` and file URLs, so neither a transport that runs a command, such as `ext::`, nor a leading dash that git would read as an option gets through. `GitRepositories` in KelpieGit runs `git clone -- URL PATH` with no timeout and `GIT_TERMINAL_PROMPT=0`, in the login environment, so the user's SSH keys and credential helpers work.

Issues: the skill tells the orchestrator to keep the issue of each task current in its tracker. It assigns the issue to the user and moves it to in progress once the start succeeded, moves it to review or testing when the worker's pull request is open, and to done when the whole task is merged. It sets story points only on an issue without them. Kelpie has no command for any of this, and `JiraCloud` only reads, so the orchestrator uses the tracker tool of its own session, and tells the user when it has none. An MCP server runs outside the sandbox under Claude Code's permission rules. A command-line tool runs in the orchestrator's sandboxed shell, so Claude Code asks before each call and before each new host, until the user allows them in `settings.local.json`.

Activity: Kelpie records what happens to each worker, and to the orchestrator as a whole, from what passes through its sockets, as `GLOSSARY.md` defines activity:

```
bin/kelpie invoke activity.show [terminal=N]
```

Each `ActivityEntry` in KelpieCore has `time` as ISO 8601 text, `actor` as `you`, `orchestrator`, `worker` or `kelpie`, a `line` and an optional `detail`. A worker's activity gets an entry when the orchestrator starts it, records a step, sends it a message, interrupts it, asks for an approval or answers its question, when its turn finishes with the first line of the last message, when it asks a question, when the user decides an approval or hands it over from the start form, and when its pull request opens or merges. `Orchestration.raise(_:for:)` records an event in the worker's activity and then wakes the orchestrator, so every event raised for a worker goes through it. A sent message keeps only its slash command, and a question only its count of options, so the record holds no prompt or question text beyond what `worker.questions` already gives. The orchestrator's own activity holds clone requests and decisions, handovers whose worker Kelpie cannot find, each launch of Kelpie, which is when `kelpie wait` prints `restarted`, and workers that left by an end, a stop or a removal, named by their branch, because a worker's activity leaves with it. A worker's activity lives in its record of the workers file as `activity`, and the orchestrator's in `<workers file without .json>.activity.json` next to it, from `WorkerFile.activityURL`. Each keeps its newest 200 entries. `activity.show` answers the orchestrator's activity, or a worker's with `terminal`, and fails for any other terminal as `worker.show` does. It is not an orchestration command, so the orchestrator's socket refuses it.

Read and steer: these commands act only on owned workers, named by terminal, and fail for any other terminal with "terminal N is not a worker of the orchestrator":

```
bin/kelpie invoke worker.show terminal=N
bin/kelpie invoke worker.send terminal=N text=TEXT
bin/kelpie invoke worker.interrupt terminal=N
bin/kelpie invoke worker.stop terminal=N
bin/kelpie invoke --timeout 90 worker.remove terminal=N
bin/kelpie worker show N
bin/kelpie worker send N --text TEXT|-
bin/kelpie worker interrupt N
bin/kelpie worker stop N
bin/kelpie worker remove N
```

`worker.show` answers the worker with `agent`, `since` and `seconds` in that state, `lastMessage` and `finished`, both times as ISO 8601 text, `workflow`, `step` and `approval`. When an owned worker's agent turns done, `noteWorkerTurn` in `MainWindow+WorkerSteering` saves the last message with the time in the worker's record, so it survives a relaunch and shows while the next turn runs. The message is the `last_assistant_message` that Claude Code hands the Stop hook, which `AgentStatus` keeps as `lastMessage` while the agent is done, clipped to 32,000 characters. The transcript may not hold that reply yet when the hook runs, so reading it then would give an earlier progress line. Only a done status without the message, such as one ended by `StopFailure` or sent by a session host of an older build, reads the transcript through the `TranscriptReading` port. `ClaudeTranscripts` in KelpieUsage finds the session file by the agent's session ID, as the Control Panel's token count does: `<session>.jsonl` in a folder of `projects` under `CLAUDE_CONFIG_DIR` from the login environment, else `~/.claude`, the largest when a resume left two. It never reads the hook payload's `transcript_path`. It reads only the file's tail, from 256 KiB doubling up to 32 MiB, until it finds the last reply of the main conversation. The message is the text blocks of that reply joined by blank lines. An interrupted turn runs no Stop hook, so the message of the turn before stays.

`worker.send` fails unless the agent is idle or done, with an error that names the state, for example "the worker in terminal 7 is running, so interrupt it first or wait until it is done". `worker.interrupt` does nothing for an idle or done agent. `worker.stop` sends SIGTERM to the agent's process, waits up to 5 s for it to end, then drops the worker from the list. The terminal and the worktree stay, and the login shell takes the tab. A worker without an agent is dropped at once. All three go to the session host as a `steer` frame, which [sessions-and-agents.md](sessions-and-agents.md) describes, and the command waits up to 2 s for the host's new status. A host that dropped the steer, because the agent moved on, fails the command with "its session host took nothing". `kelpie worker send --text -` reads the text from standard input without its final newline, and `kelpie worker stop` waits 10 s for the reply by default.

`worker.remove` is how the orchestrator cleans up a worker whose work has landed. `removeWorker` in `MainWindow+WorkerSteering` first fetches the main branch from `origin` into `origin/main` with `fetchMain`, 30 s at most, so a pull request merged on GitHub counts as merged. A fetch that fails, offline or without `origin`, leaves the last fetch. It then asks git for the deletion that `worktree.delete` would do, as [worktrees.md](worktrees.md) describes, and fails with `keepsWork` when `lostWork` of `WorktreeDeletion` names anything: a branch that is not merged into main, uncommitted changes, or detached commits that main lacks. The error lists them, adds that a failed fetch may hide a merge, and nothing changes. A program or an agent in another terminal of the worktree fails it too. So does a worker whose agent is running or waiting, with `stillWorking`, because a task may take several pull requests from the same worktree and the next one may not have a commit yet. Kelpie checks that before the fetch and again before it ends the agent. Kelpie cannot tell whether a task is over, so the skill tells the orchestrator to remove a worker only once it has opened every pull request of its task and all of them are merged. Otherwise it ends the agent as `worker.stop` does, then runs the deletion without force, so git is asked again inside the busy guard. The worktree's terminals end, its folder and all its local branches go, and the worker leaves the list with `removed`. A deletion that fails after the agent ended keeps the worker in the list without an agent. The orchestrator can never pass force. `kelpie worker remove` waits 90 s for the reply by default.

`worker.list` and `worker.show` report `pullRequest` for a worker whose branch has one, with `number`, `url`, `state` as `open`, `merged` or `closed`, and `checks` in lowercase, missing without CI. It is the pull request of the worktree's sidebar row, which [pull-requests.md](pull-requests.md) refreshes every 60 s while the window shows. `syncWorkerRows` raises `merged terminal=N number=P` when a listed worker's pull request turns merged, also on the first lookup after a launch, through `WorkerEvent.merges`.

Step: the orchestrator reports which step of its workflow a worker is in. Kelpie keeps the name, free text, in the worker's record, so it survives a relaunch, and enforces no order:

```
bin/kelpie invoke worker.step terminal=N name=TEXT
bin/kelpie worker step N NAME
```

A blank name fails with "name is required", and a terminal that is no worker fails as for show. A step raises no event.

Approvals: the orchestrator asks the user before a worker moves on, for example after a plan. Only the user decides:

```
bin/kelpie invoke worker.approve terminal=N summary=TEXT
bin/kelpie worker approve N --summary TEXT|-
bin/kelpie invoke approval.grant terminal=N [note=TEXT]
bin/kelpie invoke approval.refuse terminal=N [note=TEXT]
```

`worker.approve` is an orchestration command. It needs a summary and fails while the worker already waits for an approval, so a worker holds at most one. The approval lives in the worker's record, so it survives a quit and a relaunch, and it leaves with the worker. `approval.grant` and `approval.refuse` are the Grant and Refuse buttons of the worker's row. They are not in `CommandDescriptor.orchestration`, so the orchestrator's socket refuses them with `orchestratorOnly`. They fail for a worker without a pending approval. A decision drops the approval, saves the record and raises `approval terminal=N decision=granted|refused [note=TEXT]`, with the note only when the user typed one. Kelpie never moves the worker on itself: the orchestrator does what its workflow says on that event. `state` reports `pendingApprovals` on `orchestrator`, the approvals of workers whose terminal is there, which is `pendingApprovals` on `MainWindow` and `WorkspaceModel`. Each pending approval counts in the title bar's waiting badge, and a new one posts a notification while Kelpie is in the background, as [control-panel.md](control-panel.md) describes.

Questions: a worker's question reaches the user on the Control Panel and wakes the orchestrator at the same time. The orchestrator may answer question choices of its own workers through the Control Panel's answer path, never a permission prompt, as `docs/adr/0004` decides:

```
bin/kelpie invoke worker.questions
bin/kelpie invoke worker.answer terminal=N option=K [wait=W]
bin/kelpie worker questions
bin/kelpie worker answer N K [--wait W]
```

`worker.questions` answers the owned workers whose agent waits on a question with choices, in the order they started, each with `terminal`, `question`, the first line of its text, `options`, the labels in the agent's order, and `wait`, the start of the wait in milliseconds since 1970, which names it. Permission prompts and prompts without choices are the user's and are not listed. `WorkerQuestion` in KelpieCore decides both. `worker.answer` picks option K, from 1, through `answer` in `MainWindow+Agents`, the same path that `agent.answer` takes, so the host types the digit only while the agent still waits on the wait the app saw. `WorkerAnswerRequest` fails before anything is sent for a terminal that is no worker, as show does, for a worker without an agent, for "a permission prompt, which only the user answers", for "a prompt that only the user can answer in its terminal", for an option the question lacks, and for a late answer: a worker that "no longer waits on a question, so the user or the agent already answered it", or one that "now waits on another question" than the given `wait`. The command then waits up to 2 s for the host's new status, and fails with "its session host took nothing" when none comes. The first answer wins: an answer that crosses the user's in flight is dropped by the host and types nothing, but may still report success, because both leave the agent running.

Header band: `OrchestratorHeaderView` spans the top of the orchestrator's space, above its panes and the dashboard, in indigo, `Color.orchestrator`, the colour of orchestrator mode. It hides while the Control Panel shows. It reads `OrchestratorHeader` in KelpieCore: the state of the orchestrator's agent as Not started, Running, Waiting or Idle, the owned workers against the cap of `orchestrator.max-workers` as text such as "4 of 6 workers" and as one slot per allowed worker, and an orange count of workers that need the user, hidden at zero. Workers past a lowered cap still get a slot. The band ends with the placement menu, Workflows, which runs `orchestrator.showWorkflows`, New Session, which takes the path of File > New Orchestrator Session and so asks first, and New Worker, which opens the start form. `WorkerPlacementConfiguring` hands the window the cap with the placement whenever a setting changes.

Dashboard: the orchestrator's space shows the workers in `WorkerDashboardView`, below its terminals or as a column beside them, as `orchestrator.worker-placement` in Settings > Orchestrator says: `left`, the default, `right` or `bottom`. A user who never chose one gets the left column, and a stored choice stays. It stays inside the terminals' part, so the app's sidebar stays at the far left and the inspector keeps its sections at the far right. It is part of the space, not a section of the inspector, and it is no pane: the panes and their tabs fill the rest of the space. At the bottom it spans the full width, grows with its rows up to 300 pt and then scrolls. As a column it takes the full height and scrolls, and a drag on its inner edge resizes it between 260 and 520 pt, 320 by default. The layout file keeps that width as `workerColumnWidth`, one width for both sides. In a column, the summary, and the workflow and step, get lines of their own, the last message takes two lines, and the buttons of approval and clone boxes go under their field. The dashboard has no header of its own, and says that there are no workers yet while it holds none. The placement menu of the header band runs `settings.set` for `orchestrator.worker-placement`, so Settings and the dashboard always show the same choice, and `state` reports it among the changed settings values. Rows are grouped in this order: Needs You, Running and Done, and a group without rows is left out. Needs You holds the workers whose agent is waiting or that wait for an approval, Running those whose agent runs, and Done the rest: done, idle, and a worker without an agent. As on the Control Panel, Needs You lists the longest wait first, counted from the earlier of the approval and the waiting agent, and the other groups the latest change first. A row leads with the worker's issue, as `WorkerTitle` in KelpieCore decides: the Jira key and summary of the worktree's sidebar row, read from the branch, or the branch alone when Kelpie knows no issue, so the worker record holds no issue of its own. Its first line holds the agent's state icon, the key or branch, the summary and the time in state, which counts seconds while the agent waits. Then come the project dot and project, the branch when an issue leads, and the workflow and step as "kit › review" in indigo, then the first line of the last message. Below them sit two chips, outside the row's button. The Jira chip shows the issue type icon and the status, tinted grey, blue or green by the status category, and runs `jiraIssue.open`. The pull request chip shows the glyph and tint of the sidebar badge, the number and the status label, such as "#412 Checks failing", and runs `pullRequest.open`. Merged is purple, and failing checks get a glyph of their own, so colour is never the only difference. A chip is left out while Kelpie does not know the issue or the pull request. A pending approval adds an orange box with its summary, a field for an optional note to the orchestrator, Grant, which Return in the field also runs, and Refuse. A click on the rest of the row shows the worker's terminal in the preview, and Command-click runs `terminal.select` for it, which opens its space. The previewed row has an indigo outline. A right-click offers Copy Branch, Copy Issue Key, Open Jira Issue and Open Pull Request, which VoiceOver offers as actions too. The issue and the pull request are those of the worktree's sidebar row, so an entry is left out while Kelpie does not know them. The open entries run `jiraIssue.open` and `pullRequest.open` for the worktree's space, and the copy entries put plain text on the clipboard. `WorkerDashboard` in KelpieCore groups and orders `WorkerRow`s, each a `WorkerSnapshot` with the time its agent entered its state. `syncWorkerRows` in `MainWindow+Workers` builds them from the snapshots of `worker.list` on each sync and after each saved change to the roster, so a new field of `WorkerSnapshot` reaches both. The Control Panel overlay covers the dashboard too.

Conversation: the middle of the orchestrator's space shows its conversation by default, a native view over its terminal, as `docs/adr/0006` decides. A Conversation and Terminal switch in the header band, and the command below, flip between it and the real terminal:

```
bin/kelpie invoke orchestrator.view view=conversation|terminal
```

`ConversationView` covers the panes of the space in a hosting view of `TerminalStack`, which then hides their strips, dividers and surfaces and gives none of them the keys, so nothing typed reaches the hidden terminal. `Conversation` in KelpieCore turns the lines of the orchestrator's transcript into items: the user's messages, the orchestrator's text replies, and the tool calls that run between two replies, collapsed into one line such as "Used 3 tools · Atlassian, Bash" that expands to one line per call. A `kelpie` call is left out, because the activity records what it did, and so are the wake-ups of `kelpie wait`, caveats, reminders, meta lines, tool results and the lines of subagents. A slash command the user typed shows as theirs, such as "/review KEL-1". So does a message Claude Code handed over mid-turn, which the transcript records as a `queued_command` attachment rather than a user line. `ClaudeTranscripts.conversation(of:after:)` finds the file of the orchestrator agent's session as `lastMessage` does and reads its last 8 MiB, without the line the cut leaves. While the view shows, `followConversation` in `MainWindow+Conversation` asks every second and parses only when the file grew, and it follows the new session after New Session. `ReplyView` draws a reply block by block, as `MarkdownBlocks` in KelpieCore splits it: paragraphs, headings, bulleted and numbered lists with their depth, fenced code in a monospaced box that scrolls sideways and has a copy button, tables, quotes and rules. Each block's text keeps its inline markdown, and inline code gets a tinted background. `ReplyLinks` in KelpieCore then finds the spans that become chips inside the text, links first so a name inside a link is no mention. A worker named by its issue key, branch or "terminal N" as a whole word, so KEL-1 never matches KEL-12, becomes an indigo chip, orange while it needs the user, and a click shows it in the preview through a `kelpie-worker` link that the view's `openURL` handles. The first mention in a paragraph adds "needs you", or the issue's status when the mention is the issue key, and a table adds neither. A pull request link reads "#412", followed by its status when it belongs to a worker's worktree, and any other link reads as its host and path, such as "127.0.0.1:14319". Both open in the browser. A span inside inline code stays text. Before the orchestrator starts the view says so, and when Kelpie cannot read the transcript it says so and offers Show Terminal. `state` reports `view` on `orchestrator`, `conversation` or `terminal`.

Conversation input: the user types to the orchestrator in `ConversationInput` under the conversation, never into its hidden terminal, which is why Kelpie may type there, as `docs/adr/0006` explains:

```
bin/kelpie invoke orchestrator.send text=TEXT
bin/kelpie invoke orchestrator.interrupt
```

Return sends and Shift-Return adds a line. `orchestrator.send` steers the orchestrator's session host with `AgentSteer.type`, which pastes the text and presses Return 150 ms later as `worker.send` does, but in any state but waiting, so a message sent while a turn runs queues in Claude Code as typed text does. A waiting orchestrator refuses it, because the text could answer its prompt, and the field says to answer the prompt first. A slash command passes through as typed. Text the user left unsent in the terminal's own input box goes with the next message. The draft lives in the window's model, so it survives the switch to Terminal and back, and it clears only once the host took the text. Interrupt sends Escape through `AgentSteer.interrupt` and is disabled while no turn runs. Neither command is an orchestration command, so the orchestrator's socket refuses both.

A sent message shows at once, dimmed, before the transcript has it. `Outbox` in KelpieCore holds it until the transcript gains a user message, counted rather than matched by text, since a paste can read differently there, and it drops what a session never showed once New Session starts another. A message sent while a turn runs says that it waits for the turn to end. While the orchestrator's agent runs, a thinking line closes the list with Claude Code's spinner and the time the turn has run, from `orchestratorSince`, and it holds still under Reduce Motion. The pending messages, the thinking line and the prompt card close the list, or sit above the input while the view shows a message instead.

Orchestrator prompts: while the orchestrator's own agent waits, `AgentPromptCard` closes the conversation in orange with what it waits on: the question, or for a permission prompt the tool and its target. A single question with choices gets a numbered button per option, and a permission prompt gets Allow, Always Allow and Deny on one row with Deny in red. Each runs `agent.answer` for the orchestrator's terminal, the Control Panel's path of `docs/adr/0004`, so the host types the digit only while the agent still waits on the same prompt. A prompt the Control Panel cannot answer, such as several questions or a typed reason, shows only Open Terminal, which flips the switch to Terminal, and every card offers it as a link. The card leaves as soon as the agent no longer waits, however the prompt was answered. Before the conversation has items, the card sits above the input instead. `syncWorkerRows` reads it from the status of the orchestrator's terminals on each sync, through `AgentStatus.waitingOn`, which only a waiting agent has. A new question or new choices while the agent still waits count as more than detail, so the window syncs and the card follows.

Worker prompts: while a worker's agent waits, the same card, titled "The worker asks", answers it from the orchestrator's space. In the worker's row it replaces the line of the last message and drops its title, and its Open Terminal shows the worker's terminal in the preview. In the preview it sits below the header: above the timeline on Activity, and on Terminal between the header and the surface, which `TerminalStack` shrinks by the card's height, at most half the edge. `WorkerRow.waitingOn` carries it to the dashboard, and `WorkerPreview.waitingOn` and the `Guest` carry it to the preview.

Preview: the orchestrator's space shows one worker's real terminal at its right edge, while the terminal stays in its worktree's space, as `docs/adr/0005` decides:

```
bin/kelpie invoke orchestrator.preview terminal=N
bin/kelpie invoke orchestrator.preview
bin/kelpie invoke orchestrator.preview terminal=N tab=terminal
bin/kelpie invoke orchestrator.preview orchestrator=true
```

With `terminal`, an owned worker's, it previews that worker on its Activity tab, or on the tab that `tab` names, `activity` or `terminal`. With `orchestrator=true` it shows the orchestrator's own activity, and with nothing it closes the preview. `PreviewRequest` in KelpieCore refuses any other mix. It fails for any other terminal as `worker.show` does, and it is not an orchestration command, so the orchestrator's socket refuses it. `TerminalStack` takes the worker's surface as its `Guest` and lays it out at its right edge, 440 pt wide or at most 55% of the stack, below a header of 98 pt that `WorkerPreviewView` draws in a hosting view of the stack. The header has Activity and Terminal tabs. Only the Terminal tab places the worker's surface. On Activity, and for the orchestrator's activity, the hosting view takes the whole edge and `ActivityTimeline` lists the entries of `activity.show`, newest at the bottom, each with its actor in a colour of its own: orange for you, indigo for the orchestrator, blue for the worker and grey for Kelpie, its time, its line and its detail. The list follows new entries while it shows. A pinned Orchestrator row, `OrchestratorActivityRow`, sits above the groups of the dashboard and shows the orchestrator's activity, with a count of entries newer than the last time the user looked at it in this launch, so a relaunch starts the count again. The panes of the space take the rest, also for drops and for the frame of a new terminal. The surface stays a direct subview of the stack, as every surface does, so selecting the worktree's space shows the same terminal in its own pane, and coming back shows it in the preview again. The user types into it as into any terminal, and focusing it selects nothing, so the click keeps the orchestrator's space. The header names the worker as its row does, with the project, the branch and the terminal, a button that runs `terminal.select` for it, and one that closes the preview. The preview shows only while the orchestrator's space is selected and the Control Panel is hidden. The layout file keeps the previewed worker by session as `previewedWorker`, since a relaunch renumbers terminals, so a relaunch reopens it. The preview closes when its worker leaves the list. `state` reports on `orchestrator` the previewed terminal as `preview` with its tab as `previewTab`, and `previewsOrchestrator: true` while the orchestrator's activity shows. Each is missing otherwise.

Start form: New Worker in the dashboard's header, File > New Worker… and `invoke orchestrator.newWorker` open a popover with the project, a name or Jira issue, the workflow, the prompt and an optional model. The command opens the orchestrator's space first, as a click on its row does, so it starts the orchestrator when the space is empty. The draft lives in the window's model, so a click elsewhere closes the popover and keeps what the user typed. It is a popover rather than a sheet, because AppKit refuses to quit while a window holds a sheet. Start runs `worker.handover` with the arguments that `WorkerStartForm` in KelpieCore builds: a Jira key or link goes as `issue`, anything else as `name`, and a blank model is left out. Start stays disabled until the project, the name and the prompt are filled. A failure, such as the cap, a taken branch or an unknown issue, shows in red in the popover, which stays open so the user can correct it.

```
bin/kelpie invoke --timeout 60 worker.handover project=NAME|FOLDER|N name=TEXT|issue=LINK|KEY prompt=TEXT [model=M] [mode=MODE] [workflow=NAME]
bin/kelpie invoke orchestrator.newWorker
```

`worker.handover` takes the arguments of `worker.start` and runs `worker.start` through the registry, so the same rules, errors and cap apply, and the worker belongs to the orchestrator. It then raises `handover terminal=N workflow=NAME`, or `handover terminal=N` without a workflow, after the roster is saved. A workflow needs a running orchestrator: a terminal of the orchestrator's space with a live agent, which `state` reports as that terminal's `agent`. Without one, `WorkerHandover` fails a workflow with "a workflow needs a running orchestrator" before any worktree is made, and the form disables its workflow picker and says that the worker only runs its prompt. A worker without a workflow still raises its event, which waits in the queue for the orchestrator's next `kelpie wait`. Neither command is in `CommandDescriptor.orchestration`, because the orchestrator starts its own workers with `worker.start` and a handover is the user's.

Wait: `kelpie wait` in the orchestrator's terminal blocks until something happens to an owned worker, then prints one line per event and exits. The skill tells the orchestrator to keep exactly one running with the Bash tool's `run_in_background`, also while it owns no worker, so that a handover or a clone decision wakes it, and to start a new one after each wake, because Claude Code wakes a session when its background command ends, as `docs/adr/0003` explains. Each line is the kind, `terminal=N`, then any details as `key=value` sorted by key, with a value that is empty or holds a space, a quote or an equals sign written as a JSON string:

```
turn-finished terminal=7     noteWorkerTurn saved the last message of a turn that ended done
stopped terminal=7           worker.stop removed the worker
removed terminal=7           worker.remove deleted the worker's worktree
merged terminal=7 number=42  the pull request of the worker's branch turned merged
approval terminal=7 decision=refused note="split it"   the user granted or refused an approval, with the note if any
question terminal=7 options=3 wait=1762850000123   an owned worker started waiting on a question with choices
ended terminal=9             the worker's terminal ended, by a close, a project removal or a worktree deletion, or its agent ended on its own
handover terminal=7 workflow=plan-work-review   the user started the worker from the start form, with the workflow if any
restarted                    kelpie wait lost Kelpie, and Kelpie answers again
```

`WorkerEvents` in KelpieCore keeps the events in order while no wait runs. A wait returns every queued event at once, else the next one. Two waits take events in the order they started. The queue lives as long as the app process. `Orchestration` raises an event after it saves the roster change, so `worker.show` already has the message. `question` comes from `noteQuestion` in `Orchestration`, which `watchSession` calls on every status change, once per wait, also when the choices arrive after the wait began, and never for a permission prompt or a prompt without choices. A worker dropped at launch because its terminal did not come back raises nothing, since it has no terminal. A later event kind is a new case of `WorkerEvent.Kind`, raised where its change happens, with its details in `details`.

`wait` is a wire request, not a registry command, so `kelpie commands` does not list it and the main socket refuses it. `ControlServer` keeps it open past the 4 s deadline, which still applies to when it starts, and watches the caller's socket: a caller that leaves cancels the wait, which takes no event. A reply that cannot be written goes back to the front of the queue. A quit closes a pending wait with no reply and does not wait for it, because the wait's cancellation needs the main actor, which `app.quit` holds while it terminates. `kelpie wait` then pings each second until Kelpie answers and prints `restarted`, because a relaunch renumbers the terminals. It waits forever unless `--timeout` is given.

`state` reports `orchestrator` with `isSelected`, `folder`, `socket`, `terminals`, the IDs of its terminal tabs, and `workers`, as `worker.list` answers. Its terminals and layouts report no `project` and no `worktree`, as the Scratchpad's do, so tell them apart by that list. On the Control Panel its card names Orchestrator as the project.

## Gotchas

- `KELPIE_ORCHESTRATOR_CLAUDE` replaces `claude` in the start command. `make smoke` points it at a script that prints its arguments, so the smoke needs no Claude login. In a worker the script reports like Claude Code's hooks and prints each line typed into it, so the smoke drives send, interrupt and stop. A line that ends in `finish` ends its turn, so the smoke sees `turn-finished`. The Escape of an interrupt eats the first character of the next line it reads. It has no transcript, so the smoke never sees a last message. `scripts/run.sh` forwards it, and terminals get it blanked like the other `KELPIE_*` variables.
- The saved flags hold paths into the app bundle. A resume after the app moved points at the old bundle, and Claude Code fails on the missing prompt file.
- Claude Code asks once whether to trust the folder, and it applies the folder's settings only after that.
- The allow rules match `kelpie` by name, so the orchestrator must run the bundled tool through its `PATH`, never by a full path.
- A relaunch replays the status of each agent, so a worker that is done raises `turn-finished` again, and one that waits on a question raises `question` again with the same `wait`.
- A pasted slash command followed by Return 150 ms later runs in Claude Code 2.1.322.
- Claude Code exits on SIGTERM within 5 s and restores its keyboard, mouse, paste and screen modes.
- Claude Code asks whether to trust a new folder unless a parent folder is trusted. That dialog blocks a worker's starting prompt and fires no hook, so users should trust their workspaces folder once.
- The sidebar selects a space on Up and Down, so arrowing onto the Orchestrator row starts the orchestrator.
- Claude Code collapses a long paste into a placeholder in its input box, and the text still reaches the agent whole.
- A worker the user types into is still a worker. Text the user typed but did not submit stays in the input box, and `worker.send` adds to it.
