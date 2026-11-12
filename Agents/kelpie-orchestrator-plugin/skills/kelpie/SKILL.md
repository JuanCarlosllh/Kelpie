---
name: kelpie
description: Kelpie's orchestration commands for workers. Use before starting, listing, steering, answering or stopping a worker, waiting on one, checking the state of every agent in Kelpie, or finding or cloning the project for a task.
---

# Kelpie orchestration commands

You reach Kelpie with the `kelpie` command-line tool. Your folder's Claude Code settings let you run it without a prompt. It talks to your own socket, which runs only the commands below. Your shell runs in Claude Code's sandbox, which reaches no other Kelpie socket, so never pass `--socket` or set `KELPIE_SOCKET`. Every result is one JSON line on stdout, and every error is JSON on stderr with a non-zero exit.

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
- **The project** is the user's project name, such as `kelpie`. `kelpie projects` lists them. An unknown name fails with the list of projects.

The result is the new worker:

```
{"branch":"ACME-12/fix-login","project":"kelpie","terminal":7,"worktree":"/Users/me/kelpie/workspaces/kelpie/acme-12-fix-login"}
```

## List the workflows

```
kelpie workflows
```

It prints a JSON array of the user's workflows, each with `name` and `description`, a missing description left out:

```
[{"description":"Takes a Jira issue to an open pull request, with an approval after the plan.","name":"plan-work-review"}]
```

- **Each workflow is a skill you already have**, named `workflows:<name>`. Load it before you start a worker on it, and follow it.
- **Pass `--workflow <name>`** to `kelpie worker start`, so the user's dashboard shows it, and record each step with `kelpie worker step`.
- **The user writes the workflows.** One they add while you run is listed at once but may not be a skill until you resume. Then read `workflows/<name>/SKILL.md` in your folder instead.

## List your workers

```
kelpie worker list
```

It prints a JSON array of the workers you own, oldest first, each with `terminal`, `project`, `worktree`, `branch`, `agent`, `since`, `workflow`, `step` and `lastMessageLine`, the first line of its last message. A field without a value is missing. The agent is `idle`, `running`, `waiting` or `done`, and missing until the worker's Claude Code reports. A worker whose terminal the user closed is no longer yours.

Your workers belong to the orchestrator role, not to this conversation. After a new orchestrator session or a relaunch of Kelpie, run `kelpie worker list` to find them again. When Claude Code compacts your context, Kelpie adds that list to it for you. Load again the `workflows:<name>` skill of each workflow it shows before you send a worker its next step.

## List every agent

```
kelpie agents
```

It prints a JSON array of every agent in Kelpie, yours and the user's, each with `terminal`, `project`, `branch`, `agent`, `since` and `worker`, which is true for the workers you own:

```
[{"agent":"waiting","branch":"main","project":"kelpie","since":"2026-11-10T16:40:12Z","terminal":3,"worker":false},{"agent":"running","branch":"ACME-12/fix-login","project":"kelpie","since":"2026-11-10T16:41:02Z","terminal":7,"worker":true}]
```

- **Use it to see what else runs**, for example before you start a worker in a project where the user already has an agent.
- **It is read-only.** It never shows what an agent was asked or asks, and you act only on the agents with `worker` true.

## Find the project for a task

```
kelpie projects
```

It prints a JSON array of the user's projects, each with `name`, `folder` and `remote`, the URL of its `origin`, missing when it has none:

```
[{"folder":"/Users/me/code/app","name":"app","remote":"git@github.com:acme/app.git"}]
```

- **Match a task to the project whose remote holds its code**, then start the worker with that `name`. When two projects could fit, ask the user.
- **Never guess a project.** When none fits, ask the user, or ask to clone the repository.

## Ask the user to clone a repository

```
kelpie projects request-clone --url <git URL> --reason "<why, such as the issue whose code lives there>"
```

- **Only the user clones.** The request shows on the dashboard with Clone and Refuse. Kelpie clones into the user's projects folder and adds the clone as a project.
- **The URL** must be an https, ssh or file URL, such as `git@github.com:acme/app.git`. Ask the user for it when the task does not name it.
- **`kelpie wait` wakes with a `clone` line** when the user decides. A relaunch of Kelpie drops a request that waits, so ask again after `restarted`.

## Read a worker

```
kelpie worker show <terminal>
```

It prints the worker with `agent`, `since` and `seconds`, the time in that state, and `lastMessage`, what the worker said at the end of its most recent finished turn, with `finished`, when that turn ended, and the `workflow` and `step` you recorded:

```
{"agent":"done","branch":"ACME-12/fix-login","finished":"2026-11-10T16:40:12Z","lastMessage":"Fixed the login form. Tests pass.","project":"kelpie","seconds":42,"since":"2026-11-10T16:40:12Z","terminal":7,"worktree":"/Users/me/kelpie/workspaces/kelpie/acme-12-fix-login"}
```

- **`lastMessage` is missing until the worker finishes its first turn.** An interrupted turn leaves the message of the turn before.
- **`waiting` means the worker asks something.** A question with options is listed by `kelpie worker questions`, and you may answer it. Everything else, permission prompts included, is the user's to answer in Kelpie's Control Panel or the worker's terminal.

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

## Answer a worker's question

```
kelpie worker questions
kelpie worker answer <terminal> <option> --wait <wait>
```

`kelpie wait` wakes you with a `question` line when a worker starts waiting on a question with options. The user sees the same question in Kelpie's Control Panel at the same time.

`kelpie worker questions` prints a JSON array of the questions your workers wait on, each with `terminal`, `question`, `options` in order, and `wait`, which names that wait:

```
[{"options":["Postgres","SQLite"],"question":"Which database should the cache use?","terminal":7,"wait":1762850000123}]
```

- **Answer only when your workflow or the task brief makes the choice clear.** Otherwise leave it to the user, or ask the user and then answer.
- **`<option>` counts from 1** in the order of `options`. Always pass `--wait` with the question's `wait`, so an answer meant for an earlier question fails instead of picking an option of the next one.
- **The first answer wins.** When the user already answered, or the worker now waits on another question, the command fails and types nothing. Run `kelpie worker show` to see where the worker is.
- **Permission prompts are never yours.** They are not listed, and answering one fails. Consent comes only from the user.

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

`kelpie agents` shows every agent, but show, send, interrupt, stop and answer act only on the workers you own. Any other terminal fails with "not a worker of the orchestrator". Never act on the user's own agents.

## Wait for events

```
kelpie wait
```

Run it with the Bash tool's `run_in_background`, never in the foreground. It prints nothing until something happens to one of your workers, then exits with one line per event. Claude Code wakes you when it exits, so you spend nothing while you wait.

- **Keep exactly one `kelpie wait` running** while you own a worker. Start it right after your first `kelpie worker start`.
- **Start a new one each time it exits**, before you handle the lines it printed. Never start a second while you know one runs.
- **After a compaction, start a new one** unless you are sure one still runs. Two waits only share the events between them, while no wait leaves them queued with nothing to wake you.
- **Events are queued while no wait runs**, so the next wait prints them at once, oldest first. Nothing is lost between two waits.
- **Never poll** with `kelpie worker show` or `sleep` to find out whether a worker is done.

Each line is the event's kind, then `terminal=<N>` for a worker's event, then any details as `key=value`, sorted by key. A value with a space, a quote or an equals sign is a JSON string.

```
turn-finished terminal=7
stopped terminal=7
approval terminal=7 decision=refused note="split story 2"
question terminal=7 options=2 wait=1762850000123
ended terminal=9
handover terminal=8 workflow=plan-work-review
clone decision=granted project=app url=git@github.com:acme/app.git
restarted
```

| Line | Means | Do next |
|---|---|---|
| `turn-finished terminal=N` | The worker finished a turn and is `done`. | `kelpie worker show N` to read its `lastMessage`, then send the next step or report to the user. |
| `approval terminal=N decision=granted` | The user granted the approval, maybe with a `note`. | Read the note, then send the worker its next step. |
| `approval terminal=N decision=refused` | The user refused it, maybe with a `note` that says why. | Tell the worker what to change, or ask the user, and ask again when it is ready. |
| `question terminal=N options=K wait=W` | The worker waits on a question with K options. The user sees it too. | `kelpie worker questions`, then answer with `--wait W` if the choice is clear, else leave it to the user. |
| `stopped terminal=N` | You stopped the worker. | Nothing. It is no longer yours. |
| `ended terminal=N` | The user closed the worker's terminal, removed its project or deleted its worktree. | Tell the user. It is no longer yours. |
| `handover terminal=N workflow=W` | The user started worker N from Kelpie's form and handed it to you. It already runs its starting prompt. | Load the `workflows:W` skill, record the step the worker is in, and take it through the workflow. Without `workflow`, follow the worker and report to the user when it is done. |
| `clone decision=granted project=P url=U` | The user cloned the repository as project P. | Start the worker that needed it in project P. |
| `clone decision=refused url=U` | The user does not want the repository cloned. | Ask the user how to go on with the task that needed it. |
| `restarted` | Kelpie quit or was unreachable and answers again. Terminal numbers may have changed. | `kelpie worker list` to learn the new numbers, then start a new wait. |

An unknown kind may appear in a later Kelpie. Read its terminal and run `kelpie worker show`.
