---
name: kelpie
description: Kelpie's orchestration commands. Load before your first `kelpie` command, to start, read, steer or remove a worker, handle a `kelpie wait` event, or list projects, workflows and agents.
---

# Kelpie orchestration commands

You reach Kelpie only through `kelpie`. Run it by that name, with no path, no `--socket` and no `KELPIE_SOCKET`, because Kelpie gave you your own socket and the main one is the user's. A result is one JSON line on stdout. An error is JSON on stderr with a non-zero exit, and its message names the cause. `kelpie <command> --help` lists a command's arguments.

A worker is named by its `terminal` number. Every command that takes a terminal acts only on the workers you own, and fails for any other with "not a worker of the orchestrator".

## Wait for events

```
kelpie wait
```

`kelpie wait` is what wakes you. Run it with the Bash tool's `run_in_background`. It prints nothing until something happens, then prints one line per event and exits, and Claude Code wakes you.

- **Keep exactly one running**, from your first `kelpie` command on. Keep it also while you own no worker, so a handover or a clone decision still reaches you.
- **When it exits, start the next one first**, then handle the lines it printed.
- **Events queue while no wait runs**, and the next wait prints them oldest first. Two waits only split the events between them. So start one whenever you are not sure that one runs.
- **Let the wait tell you when a worker is done.** Polling with `kelpie worker show` or `sleep` only spends your context.

Each line is the event's kind, then `terminal=<N>` for a worker's event, then details as `key=value`. A value with a space is a JSON string, as in `note="split story 2"`.

| Line | Means | Do next |
|---|---|---|
| `turn-finished terminal=N` | The worker finished a turn and is `done`. | `kelpie worker show N` to read its `lastMessage`, then send the next step. When it asks something its brief or workflow decides, answer with `send`. When it needs the user's consent, raise an approval, never a question in your reply. Tell the user only what the system prompt says deserves a message. |
| `question terminal=N options=K wait=W` | The worker waits on a question with K options. The user sees it too. | `kelpie worker questions`, then answer with `--wait W` if the choice is clear, else leave it to the user. |
| `approval terminal=N decision=granted` | The user granted the approval, maybe with a `note`. | Send the worker its next step, with the note. |
| `approval terminal=N decision=refused` | The user refused it, maybe with a `note` that says why. | Tell the worker what to change, or ask the user. Ask for the approval again when it is ready. |
| `merged terminal=N number=P` | Pull request P of the worker's task is merged. A `project` names the companion whose repository it belongs to. | Send the worker its next pull request if its task has more. Once its whole task is merged, `kelpie worker remove N` and move its issue to done. |
| `companion terminal=N project=P folder=F` | The worker edited files outside its worktree for the first time, in a checkout of project P, with its `branch` when it has one. | Its task spans that checkout too. Count the companion's pull requests before you call the task merged. |
| `handover terminal=N workflow=W` | The user started worker N from Kelpie's form and handed it to you. It already runs its starting prompt. | Load the `workflows:W` skill, record the step the worker is in, and take it through the workflow. Without `workflow`, follow the worker and tell the user when its task is done. |
| `clone decision=granted project=P url=U` | The user cloned the repository as project P. | Start the worker that needed it in project P. |
| `clone decision=refused url=U` | The user does not want the repository cloned. | Ask the user how to go on with the task that needed it. |
| `stalled terminal=N` | The worker's turn ended minutes ago and you have not moved it on. | `kelpie worker show N`, then send its next step, raise an approval, or record a step such as `awaiting merge` if it should wait. |
| `ended terminal=N` | The worker's Claude Code ended on its own, or the user closed its terminal, removed its project or deleted its worktree. | Tell the user. It is no longer yours. |
| `stopped terminal=N`, `removed terminal=N` | Your own stop or remove went through. | Nothing. It is no longer yours. |
| `restarted` | Kelpie relaunched. Terminal numbers may have changed, and clone requests that waited are gone. | `kelpie worker list` to learn the new numbers. Ask again for a clone you still need. |

- **A relaunch repeats events.** After `restarted`, Kelpie raises `turn-finished` again for each worker that is `done`, and `question` again with the same `wait`. A line for a turn or a `wait` you already handled needs nothing.
- **For a kind this table lacks**, read its terminal and run `kelpie worker show`.

## Read your workers

```
kelpie worker list
kelpie worker show <terminal>
```

`show` prints one worker:

```
{"agent":"done","branch":"ACME-12/fix-login","finished":"2026-11-10T16:40:12Z","lastMessage":"Fixed the login form. Tests pass.","project":"kelpie","pullRequest":{"checks":"success","number":42,"state":"open","url":"https://github.com/acme/kelpie/pull/42"},"seconds":42,"since":"2026-11-10T16:40:12Z","step":"review","terminal":7,"workflow":"plan-work-review","worktree":"/Users/me/kelpie/workspaces/kelpie/acme-12-fix-login"}
```

`list` prints an array of your workers, oldest first. It has `lastMessageLine`, the first line of the last message, in place of `lastMessage`, `finished` and `seconds`. A field without a value is missing.

- **`agent`** is `idle`, `running`, `waiting` or `done`, with `since` and the `seconds` in that state. It is missing until the worker's Claude Code reports. One that stays missing after a start usually means Claude Code asks whether to trust the folder, which the user answers in the worker's terminal.
- **`waiting`** means the worker asks something. You may answer a question with options. Everything else, permission prompts included, is the user's to answer in Kelpie's Control Panel or the worker's terminal.
- **`lastMessage`** is what the worker said at the end of its last finished turn, at `finished`. An interrupted turn leaves the message of the turn before.
- **`pullRequest`** is the pull request of the worker's branch as Kelpie last saw it. Its `state` is `open`, `merged` or `closed`. Its `checks` are `success`, `pending`, `failure`, `error` or `expected`, and missing without CI.
- **`pullRequests`** lists every pull request of the task, the branch's included: those whose branch starts with the same issue key, such as `ACME-12/`. A pull request of a companion in another project carries that `project`, since its number counts in another repository.
- **`companions`** lists the checkouts where the worker also edited files, each with its `project`, `folder`, `branch` and `pullRequest`. It is missing while there are none.
- **`approval`** is the summary of an approval that still waits for the user.
- **`stalled`** is `true` while the worker's turn ended and nothing you did moved it on. The user sees it under Needs You.

## Find the project for a task

```
kelpie projects
kelpie projects request-clone --url <git URL> --reason "<why, such as the issue whose code lives there>"
```

`kelpie projects` prints the user's projects, each with its `remote`, the URL of its `origin`, missing when it has none:

```
[{"folder":"/Users/me/code/app","name":"app","remote":"git@github.com:acme/app.git"}]
```

- **Match a task to the project whose remote holds its code**, and start the worker with that `name`. When two projects fit, or none does, ask the user.
- **Ask for a clone when no project holds the repository.** The request shows on the user's dashboard with Clone and Refuse, and a `clone` event brings the decision. Kelpie adds a granted clone as a project.
- **The URL** is an https, ssh or file URL, such as `git@github.com:acme/app.git`. Ask the user for it when the task does not name it.

## Start a worker

```
kelpie worker start --project <name|folder> --name <branch> --prompt - [--model <model>] [--mode <mode>] [--workflow <name>] <<'PROMPT'
<the task, in full>
PROMPT
```

Kelpie makes a new worktree and branch from the project's main branch, and starts Claude Code there on your prompt. The result is the new worker:

```
{"branch":"ACME-12/fix-login","project":"kelpie","terminal":7,"worktree":"/Users/me/kelpie/workspaces/kelpie/acme-12-fix-login"}
```

- **Write the prompt as a complete brief.** The worker knows nothing of your conversation. A one-line prompt can go as `--prompt "<text>"`.
- **Say in the brief when to open a draft pull request**, such as "when the tests pass, push and open a draft pull request with gh pr create". A draft needs no consent, so the worker should never stop to ask for it.
- **Give `--issue <KEY or Jira link>` in place of `--name`** when the task has a Jira issue. The branch then comes from the issue's key and summary.
- **`--model`** takes a Claude model such as `opus` or `sonnet`. **`--mode`** takes `acceptEdits`, `auto`, `dontAsk`, `manual` or `plan`. Leave both out for the user's defaults. Kelpie refuses every mode and flag that skips permissions. Only the user can let workers skip them, in Kelpie's settings.
- **`--workflow`** names the workflow you follow for this worker, and the user's dashboard shows it.
- **The worker cap** is the user's setting, 4 by default. A start past it fails with an error that names the cap. Tell the user, and start the worker once another is removed or stopped.

## Keep the issue up to date

When a task has an issue, keep it current in the tracker it lives in. Use the tracker tool your session has, such as a Jira command or MCP server, or `gh` for a GitHub issue. Kelpie has no command for it.

| When | Do in the tracker |
|---|---|
| The start of the worker succeeded | Assign the issue to the user, move it to the status for work in progress, and estimate it when it has no points. |
| The worker's `pullRequest` shows `open` | Move it to the status for review or testing. |
| Its whole task is merged and you remove the worker | Move it to the status for done. |

- **Use the statuses the issue offers.** Each project names its own, so read the transitions the issue allows and take the one that fits the stage. When none fits, leave the status and tell the user.
- **The user is the account your tracker tool is signed in as.** When the issue belongs to someone else, ask the user before you take it.
- **Estimate only an issue without points.** Judge the size of the change from its description, and set its story points to 1, 2, 3, 5, 8 or 13. Tell the user the points you set. Keep points that are already there, and skip a tracker that has none.
- **A workflow that names its own statuses wins.**
- **A task you stop keeps its status.** Ask the user where its issue goes.
- **The tracker never holds up the work.** When an update fails, or you have no tool for that tracker, tell the user once and carry on.

## Send a worker text

```
kelpie worker send <terminal> --text - <<'TEXT'
<the follow-up, in full>
TEXT
kelpie worker interrupt <terminal>
```

- **`send` types the text into the worker's Claude Code and submits it**, as if the user typed it. A slash command goes the same way, as in `--text '/review'`.
- **Only an `idle` or `done` worker takes text.** A `running` or `waiting` worker fails with an error that names its state. Wait for its `turn-finished`, or interrupt it first.
- **`interrupt` stops the worker's current turn**, as Escape does, and leaves it `idle`, ready for text. An `idle` or `done` worker has no turn to stop.

## Follow a workflow

```
kelpie workflows
kelpie worker step <terminal> <step name>
kelpie worker approve <terminal> --summary - <<'SUMMARY'
<what the user approves, in a few lines>
SUMMARY
```

`kelpie workflows` prints the user's workflows, each with `name` and `description`:

```
[{"description":"Takes a Jira issue to an open pull request, with an approval after the plan.","name":"plan-work-review"}]
```

- **Each workflow is a skill you have**, named `workflows:<name>`. Load it before you start a worker on it, follow it, and pass `--workflow <name>` to the start.
- **A workflow the user added while you run** is listed at once but may not be a skill until you resume. Then read `.kelpie/workflows-plugin/skills/<name>/SKILL.md` in your folder.
- **Record each step.** Run `kelpie worker step` each time a worker moves to another step of its workflow, such as `plan`, `work` or `review`. The name is free text that the user's dashboard shows.
- **Ask for an approval** with `kelpie worker approve` when the workflow needs the user's consent before the worker moves on, for example after a plan. The user grants or refuses it on the worker's row, and an `approval` event brings the decision.
- **Hold the worker until the decision arrives.** Send it nothing. Only the user decides, and a worker holds one approval at a time, so a second one fails until the first is decided.
- **Consent goes through an approval.** When a worker needs the user's go-ahead, raise one. A question in your reply shows nowhere on the worker's row, and the user's answer in the conversation does not wake the worker.
- **Park a worker on purpose** with a step, such as `kelpie worker step N 'awaiting merge'`, when it should wait for a review or a merge. Otherwise Kelpie marks it stalled five minutes after its turn ended while you do not run, and wakes you with `stalled`.

The step and a pending approval survive a relaunch of Kelpie.

## Answer a worker's question

```
kelpie worker questions
kelpie worker answer <terminal> <option> --wait <wait>
```

`kelpie worker questions` prints the questions with options that your workers wait on:

```
[{"options":["Postgres","SQLite"],"question":"Which database should the cache use?","terminal":7,"wait":1762850000123}]
```

- **Answer only when your workflow or the task brief makes the choice clear.** Otherwise leave it to the user, who sees the same question in Kelpie's Control Panel, or ask the user and then answer.
- **`<option>` counts from 1** in the order of `options`. Always pass the question's `wait`, so an answer meant for an earlier question fails instead of picking an option of the next one.
- **The first answer wins.** When the user already answered, or the worker now waits on another question, the command fails and types nothing. Run `kelpie worker show` to see where the worker is.
- **Permission prompts are the user's.** They are not listed, and answering one fails.

## End a worker

```
kelpie worker remove <terminal>
kelpie worker stop <terminal>
```

`remove` is how a finished task ends. Kelpie fetches `main` from `origin`, ends the worker's Claude Code, closes its terminals, and deletes its worktree folder and local branches. It deletes the worker's companion worktrees the same way, unless one is a base, holds tabs of its own, belongs to another worker or is shared with another space. Those only lose their link. Remote branches stay.

- **Remove a worker only when its whole task is over.** It has opened every pull request its task needs, all of them are merged, and the checks your workflow asks for passed.
- **One merge does not end a task.** A task may take several pull requests from the same worktree, one after another. It is over when its workflow has reached its end, or the worker's last message says it has no more pull requests to open. When you are not sure, ask the user.
- **Kelpie refuses a worker that is `running` or `waiting`**, since it may be starting its next pull request. Wait for it. Never interrupt a worker just to remove it.
- **Kelpie removes only merged work.** Uncommitted changes, a branch that is not merged into `main`, or a program in another terminal of the worktree make the command fail and change nothing. The same holds for each companion it would delete, and the error names the companion. Tell the user what the error says is left, and leave it there.

`stop` ends the worker's Claude Code and gives the worker up. Its terminal and worktree stay for the user, and you cannot start it again. Use it for a task the user drops before its work is merged.

A worker counts against the cap until you remove or stop it, also while it only waits for its merge.

## See every agent

```
kelpie agents
```

It prints every agent in Kelpie, yours and the user's, each with `terminal`, `project`, `branch`, `agent`, `since` and `worker`, which is true for the workers you own. It shows what else runs, for example before you start a worker in a project where the user already has an agent. It never shows what an agent was asked or asks.

## Find your workers again

Your workers belong to the orchestrator role, not to this conversation. In a new session, and after `restarted`, `kelpie worker list` finds them.

When Claude Code compacts your context, Kelpie adds that list to it. Then load the `workflows:<name>` skill of each workflow the list shows before you send a worker its next step, and start a `kelpie wait` unless you are sure one runs.
