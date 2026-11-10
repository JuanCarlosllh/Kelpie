---
name: kelpie
description: Kelpie's orchestration commands for workers. Use before starting, listing, steering or stopping a worker, or waiting on one.
---

# Kelpie orchestration commands

You reach Kelpie with the `kelpie` command-line tool. Your folder's Claude Code settings let you run it without a prompt. It talks to your own socket, which runs only the commands below. Every result is one JSON line on stdout, and every error is JSON on stderr with a non-zero exit.

A worker is named by its `terminal` number. Use that number whenever a command asks for a worker.

## Start a worker

```
kelpie worker start --project <name|folder|id> --name <branch> --prompt - [--model <model>] [--mode <mode>] <<'PROMPT'
<the task, in full>
PROMPT
```

- **Kelpie makes a new worktree and branch** in the project from its main branch, then starts Claude Code there with your text as its starting prompt.
- **Give `--issue <KEY or Jira link>` instead of `--name`** when the task has a Jira issue. The branch then comes from the issue's key and summary.
- **Write the prompt as a complete brief.** The worker knows nothing of your conversation. Pass it on standard input with `--prompt -` and a quoted heredoc, or as `--prompt "<text>"` when it is one line.
- **`--model`** takes a Claude model such as `opus` or `sonnet`. **`--mode`** takes `acceptEdits`, `auto`, `dontAsk`, `manual` or `plan`. Leave both out to use the user's defaults.
- **Kelpie refuses any way to skip permissions.** Never try `bypassPermissions` or a dangerous flag.
- **The worker cap** is a setting, 4 by default. A start past it fails with an error that names the cap. Tell the user and wait for a worker to finish instead of retrying.
- **The project** is the user's project name, such as `kelpie`. An unknown name fails with the list of projects.

The result is the new worker:

```
{"branch":"ACME-12/fix-login","project":"kelpie","terminal":7,"worktree":"/Users/me/kelpie/workspaces/kelpie/acme-12-fix-login"}
```

## List your workers

```
kelpie worker list
```

It prints a JSON array of the workers you own, oldest first, each with `terminal`, `project`, `worktree`, `branch` and `agent`. The agent is `idle`, `running`, `waiting` or `done`, and missing until the worker's Claude Code reports. A worker whose terminal the user closed is no longer yours.

Your workers belong to the orchestrator role, not to this conversation. After a new orchestrator session or a relaunch of Kelpie, run `kelpie worker list` to find them again.

## Not available yet

Reading a worker's last message, sending it text, interrupting or stopping it, and waiting for events are not available in this version. Tell the user to check on a worker in its terminal.
