# Kelpie

Kelpie is a native macOS environment where people and coding agents work side by side in projects and their worktrees.

## Workspace

**Project**:
A folder the user added to Kelpie, usually the base checkout of a git repository.

**Space**:
A place in the sidebar that holds terminals: the base of a project, one of its worktrees, or the scratchpad.

**Worktree**:
A second checkout of a project's repository in a folder of its own, usually on a branch of its own. Each one is a space under its project.

**Companion worktree**:
A worktree or base, of another project or the same one, where an agent of a different space also edits files. The link belongs to the space the agent runs in, so it outlives the agent.
_Avoid_: Linked worktree, child, secondary

**Agent**:
A coding agent program, such as Claude Code, running in a terminal, with a state of idle, running, waiting or done.
_Avoid_: Bot, assistant

**Conversation**:
What the user and a Claude Code agent say to each other in one session: the user's messages, and the agent's replies and questions to the user. A tab that runs Claude Code shows either its conversation or its terminal.
_Avoid_: Chat, log, UI mode

## Orchestration

**Orchestrator**:
The one Claude Code session, global to the app, that starts workers, follows their progress and talks to them on the user's behalf.
_Avoid_: Manager, lead, coordinator

**Worker**:
An agent in its own worktree that belongs to the orchestrator, which may message, interrupt or stop it. The user knows a worker by the issue it works on, or by its branch when it has none.
_Avoid_: Child, subagent, teammate

**Stalled worker**:
A worker whose turn ended and that the orchestrator has not moved on since: no message, step, approval or answer. Its agent is done, but its task is not.
_Avoid_: Stuck, hung, done worker

**Activity**:
The record of what happened to one worker, or to the orchestrator as a whole, and of what the orchestrator did about it.
_Avoid_: Feed, log, history

**Control Panel**:
The board of every agent in every space, where the user answers waiting agents from one place.
_Avoid_: Inbox, queue

**Approval**:
A request that the orchestrator raises before a worker moves on, which only the user can grant or refuse.
_Avoid_: Gate, sign-off, checkpoint

**Workflow**:
A user-written skill that tells the orchestrator how to take a worker through a kind of task, for example plan, stories, work and review.
_Avoid_: Pipeline, recipe, template

**Step**:
The named stage of its workflow that a worker is in, as the orchestrator last reported it.
_Avoid_: Phase, stage, task
