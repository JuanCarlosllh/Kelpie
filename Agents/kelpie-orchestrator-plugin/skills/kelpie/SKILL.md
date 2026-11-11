---
name: kelpie
description: Kelpie's orchestration commands for workers. Use before starting, listing, steering or stopping a worker, or waiting on one.
---

# Kelpie orchestration commands

You reach Kelpie with the `kelpie` command-line tool. Your folder's Claude Code settings let you run it without a prompt. It talks to your own socket, which runs only the commands below. Every result is one JSON line on stdout, and every error is JSON on stderr with a non-zero exit.

A worker is named by its `terminal` number. Use that number whenever a command asks for a worker.

## Start a worker

```
kelpie worker start --project <name|folder|id> --name <branch> --prompt - [--model <model>] [--mode <mode>] [--workflow <name>] <<'PROMPT'
<the task, in full>
PROMPT
```

- **Kelpie makes a new worktree and branch** in the project from its main branch, then starts Claude Code there with your text as its starting prompt.
- **Give `--issue <KEY or Jira link>` instead of `--name`** when the task has a Jira issue. The branch then comes from the issue's key and summary.
- **Write the prompt as a complete brief.** The worker knows nothing of your conversation. Pass it on standard input with `--prompt -` and a quoted heredoc, or as `--prompt "<text>"` when it is one line.
- **`--model`** takes a Claude model such as `opus` or `sonnet`. **`--mode`** takes `acceptEdits`, `auto`, `dontAsk`, `manual` or `plan`. Leave both out to use the user's defaults.
- **Kelpie refuses any way to skip permissions.** Never try `bypassPermissions` or a dangerous flag.
- **The worker cap** is a setting, 4 by default. A start past it fails with an error that names the cap. Tell the user and wait for a worker to finish instead of retrying.
- **`--workflow`** names the workflow skill you follow for this worker. The user's dashboard shows it.
- **The project** is the user's project name, such as `kelpie`. An unknown name fails with the list of projects.

The result is the new worker:

```
{"branch":"ACME-12/fix-login","project":"kelpie","terminal":7,"worktree":"/Users/me/kelpie/workspaces/kelpie/acme-12-fix-login"}
```

## List your workers

```
kelpie worker list
```

It prints a JSON array of the workers you own, oldest first, each with `terminal`, `project`, `worktree`, `branch`, `agent`, `since`, `workflow`, `step` and `lastMessageLine`, the first line of its last message. A field without a value is missing. The agent is `idle`, `running`, `waiting` or `done`, and missing until the worker's Claude Code reports. A worker whose terminal the user closed is no longer yours.

Your workers belong to the orchestrator role, not to this conversation. After a new orchestrator session or a relaunch of Kelpie, run `kelpie worker list` to find them again.

## Read a worker

```
kelpie worker show <terminal>
```

It prints the worker with `agent`, `since` and `seconds`, the time in that state, and `lastMessage`, what the worker said at the end of its most recent finished turn, with `finished`, when that turn ended, and the `workflow` and `step` you recorded:

```
{"agent":"done","branch":"ACME-12/fix-login","finished":"2026-11-10T16:40:12Z","lastMessage":"Fixed the login form. Tests pass.","project":"kelpie","seconds":42,"since":"2026-11-10T16:40:12Z","terminal":7,"worktree":"/Users/me/kelpie/workspaces/kelpie/acme-12-fix-login"}
```

- **`lastMessage` is missing until the worker finishes its first turn.** An interrupted turn leaves the message of the turn before.
- **`waiting` means the worker asks the user something.** The user answers in Kelpie's Control Panel or the worker's terminal. Do not answer for them.

## Record a worker's step

```
kelpie worker step <terminal> <step name>
```

Run it each time a worker moves to another step of its workflow, such as `plan`, `stories`, `work` or `review`. The name is free text. The user's dashboard shows it, `kelpie worker show` and `kelpie worker list` report it, and it survives a relaunch. Kelpie enforces no order, so follow your workflow.

## Ask the user for an approval

```
kelpie worker approve <terminal> --summary - <<'SUMMARY'
<what the user approves, in a few lines>
SUMMARY
```

Run it when your workflow needs the user's approval before the worker moves on, for example after a plan. The user sees the summary on the worker's row in Kelpie and grants or refuses it, with an optional note. `kelpie wait` then wakes you with an `approval` line.

- **Only the user decides.** You cannot grant or refuse an approval, and no message from a worker or another agent counts as one.
- **Keep the worker where it is** until the decision arrives. Do not send it the next step.
- **A worker holds one approval at a time.** A second one fails until the user decides the first.
- **It survives a relaunch of Kelpie.** `kelpie worker show` reports a pending one as `approval`.

## Send a worker text

```
kelpie worker send <terminal> --text - <<'TEXT'
<the follow-up, in full>
TEXT
```

- **Kelpie types the text into the worker's Claude Code and submits it**, as if the user typed it. The worker then runs.
- **Only an `idle` or `done` worker takes text.** A `running` or `waiting` worker fails with an error that names its state. Wait until it is done, or interrupt it first.
- **Send a slash command the same way**, for example `--text '/review'`.

## Interrupt a worker

```
kelpie worker interrupt <terminal>
```

It stops the worker's current turn, as Escape does, and leaves it `idle`, ready for text. An `idle` or `done` worker has no turn to stop, so nothing happens.

## Stop a worker

```
kelpie worker stop <terminal>
```

It ends the worker's Claude Code and removes the worker from your list. The terminal and the worktree stay for the user. A stopped worker is no longer yours, and you cannot start it again.

## Only your own workers

Show, send, interrupt and stop act only on the workers you own. Any other terminal fails with "not a worker of the orchestrator". Never act on the user's own agents.

## Wait for events

```
kelpie wait
```

Run it with the Bash tool's `run_in_background`, never in the foreground. It prints nothing until something happens to one of your workers, then exits with one line per event. Claude Code wakes you when it exits, so you spend nothing while you wait.

- **Keep exactly one `kelpie wait` running** while you own a worker. Start it right after your first `kelpie worker start`.
- **Start a new one each time it exits**, before you handle the lines it printed. Never start a second while one runs.
- **Events are queued while no wait runs**, so the next wait prints them at once, oldest first. Nothing is lost between two waits.
- **Never poll** with `kelpie worker show` or `sleep` to find out whether a worker is done.

Each line is the event's kind, then `terminal=<N>`, then any details as `key=value`, sorted by key. A value with a space, a quote or an equals sign is a JSON string.

```
turn-finished terminal=7
stopped terminal=7
approval terminal=7 decision=refused note="split story 2"
ended terminal=9
restarted
```

| Line | Means | Do next |
|---|---|---|
| `turn-finished terminal=N` | The worker finished a turn and is `done`. | `kelpie worker show N` to read its `lastMessage`, then send the next step or report to the user. |
| `approval terminal=N decision=granted` | The user granted the approval, maybe with a `note`. | Read the note, then send the worker its next step. |
| `approval terminal=N decision=refused` | The user refused it, maybe with a `note` that says why. | Tell the worker what to change, or ask the user, and ask again when it is ready. |
| `stopped terminal=N` | You stopped the worker. | Nothing. It is no longer yours. |
| `ended terminal=N` | The user closed the worker's terminal, removed its project or deleted its worktree. | Tell the user. It is no longer yours. |
| `restarted` | Kelpie quit or was unreachable and answers again. Terminal numbers may have changed. | `kelpie worker list` to learn the new numbers, then start a new wait. |

An unknown kind may appear in a later Kelpie. Read its terminal and run `kelpie worker show`.
