# Orchestrator mode

Status: ready-for-agent

## Goal

One place to start agents on tasks, follow their progress, and answer their questions. A Claude Code session, the orchestrator, drives other agents, the workers, through user-written workflows. Kelpie owns the state: workers, steps and approvals. Waiting agents are answered from the Control Panel that main already has. The orchestrator, the interface and `bin/kelpie` are clients of that state.

Terms follow `GLOSSARY.md`. Decisions with trade-offs are in `docs/adr/`. ADR 0004 supersedes ADR 0002.

## Orchestrator

- There is one orchestrator for the whole app. It is a space of its own, a fixed row at the top of the sidebar next to the Control Panel row.
- Selecting the row shows the orchestrator's terminal and the worker dashboard section.
- Kelpie starts it the first time the user opens the entry, then resumes it on every relaunch like other agents.
- It runs Claude Code in its own folder, outside every project.
- A bundled plugin loads into its terminal only. The plugin holds:
  - the system prompt, passed with `--append-system-prompt-file` so it survives resume;
  - the skill that documents Kelpie's orchestration commands;
  - the workflows folder.
- Claude Code's file-editing tools are disabled. The system prompt forbids editing code through the shell. Its own subagents may research only.
- Its folder's Claude Code settings allow `bin/kelpie` without a prompt, and turn on the sandbox with only its socket allowed and no way to run a command outside it.
- Its terminal gets its own socket, which answers orchestration commands only. Every other terminal keeps the blanked `KELPIE_*` variables.
- Workers belong to the orchestrator role, not to one conversation. "New Orchestrator Session" starts a fresh conversation, which finds its workers with the list command.

## Workers

- A worker is a Claude Code agent in a new worktree of its own. The branch comes from a Jira issue when one is given. A worker never runs in a project's base and never shares a worktree.
- A worker is an ordinary terminal in its worktree's space. The user can type into it at any time.
- Its first instruction is the starting prompt of Claude Code, not typed text.
- The start command accepts a model and a permission mode. Without them, the user's Claude Code defaults apply. Kelpie refuses any flag that skips permissions.
- Text reaches a worker only when its agent is idle or done. A running worker returns an error with its state, unless the orchestrator interrupts it first.
- When a step finishes, Kelpie saves the worker's last message, read from the Claude Code session file that the agent's session ID names. Workers get no Kelpie socket and no reporting contract.
- Stop interrupts and ends the agent, keeps the terminal and the worktree, and removes the worker from the orchestrator's list.
- Kelpie never merges, closes or deletes. A workflow ends at an open pull request at the latest.
- A setting caps the number of workers the orchestrator owns, default 4. Starting one past the cap fails with a clear error. There is no queue.
- Ownership, workflow and step survive a quit and relaunch.
- Only Claude Code workers in this version. Workers cannot start workers.

## Commands for the orchestrator

| Command | Does |
|---|---|
| workflows | Lists workflows with name and description |
| start | Starts a worker: workflow, project, issue or name, optional prompt, model, permission mode |
| list | Lists owned workers |
| agents | Lists every agent with its project, branch, state, since and whether it is a worker, never its prompt or question |
| projects | Lists the projects with name, folder and remote, so the orchestrator matches a task to its repository |
| request-clone | Asks the user to clone a repository into the projects folder of Settings, which adds it as a project |
| show | State, step, since, last message of one worker |
| send | Sends text to an idle or done worker |
| interrupt | Interrupts a worker |
| stop | Stops a worker, as Workers describes |
| step | Records the worker's current step name |
| questions | Lists the waiting questions of owned workers with their choices |
| answer | Answers a question choice of an owned worker through the Control Panel's answer path, never a permission prompt |
| approve | Raises an approval for an owned worker with a summary |
| wait | Runs in the background and exits with one line on the next event |

The orchestrator sees the status of every agent, but acts only on its own workers. Each command is a `CommandRegistry` command, so the interface and the socket share one path.

## Workflows and approvals

- A workflow is a skill in the workflows folder, `~/Library/Application Support/Kelpie/workflows`, which every build and checkout shares. Settings has a button that opens the folder.
- The user's global skills and plugins, such as kit, load in the orchestrator as usual. A workflow can tell it to send their slash commands to a worker.
- Kelpie does not parse workflows. It records the step name that the orchestrator reports, as `docs/adr/0001` explains.
- An approval shows on the worker's row in the dashboard and counts in the waiting badge. Only the user can grant or refuse it, and the orchestrator learns the decision through `wait`.
- The start form in the orchestrator section uses the same start command, then hands the worker to the orchestrator as an event with the workflow name. Without a running orchestrator, the form starts workers with no workflow only.
- Kelpie reads no files of any workflow tool and turns on no unattended mode.

## Answering waiting agents

- Main's Control Panel is where the user answers: its Needs You column lists every waiting agent, and its cards answer permission dialogs and single questions by typing the option's digit through the session host. ADR 0004 records why this replaced the waiting hooks.
- Prompts the Control Panel cannot answer stay in the terminal: several questions, multiple choice, a typed reason and MCP forms.
- A worker's question also wakes the orchestrator through `wait`. The orchestrator may answer question choices of its own workers. The first answer wins, because the host drops a late answer.
- Permission prompts and approvals go only to the user. A message from another agent never grants consent.
- A title bar badge counts waiting agents and pending approvals, and opens the Control Panel.
- A system notification fires for a new waiting agent or approval while Kelpie is not active. A setting turns it off.

## Events

`wait` exits with one line for each of these events:
- a worker's step finished;
- a worker asked a question;
- an approval was granted or refused;
- a worker ended or stopped;
- a worker was handed over from the start form.

The orchestrator fetches details with `show` or `questions`, as `docs/adr/0003` describes.

## Dashboard

Each worker row shows:
- its project and branch;
- its workflow and step;
- its agent state and the time in that state;
- its pull request badge;
- the first line of its last message.

Rows are grouped in this order: needs you, running, done. A click opens the worker's space.

## Out of scope

- Agents other than Claude Code.
- Nested workers.
- A task graph or dependencies between workers.
- A queue past the cap.
- Workflows stored in a project's repository.
- Taking over agents that the user started.
- An MCP wrapper for the commands.
- Merging, closing and deleting.

## Tickets

One file per ticket in `issues/`, each with its blockers.

| Ticket | Blocked by |
|---|---|
| 01 Hook visibility test | None |
| 02 Orchestrator entry and session | None |
| 03 Start workers from the orchestrator | 02 |
| 04 Read and steer workers | 03 |
| 05 Wait for events | 03 |
| 06 Dashboard and step names | 04 |
| 07 Worker questions in the inbox | wontfix, see ADR 0004 |
| 08 Inbox for every agent | wontfix, see ADR 0004 |
| 09 The orchestrator answers questions | 04, 05 |
| 10 Waiting badge and notifications | None |
| 11 Workflows folder | 02 |
| 12 Start form | 05, 11 |
| 13 Approvals | 05, 06 |
