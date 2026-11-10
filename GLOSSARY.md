# Kelpie

Kelpie is a native macOS environment where people and coding agents work side by side in projects and their worktrees.

## Workspace

**Project**:
A folder the user added to Kelpie, usually the base checkout of a git repository.

**Space**:
A place in the sidebar that holds terminals: the base of a project, one of its worktrees, or the scratchpad.

**Agent**:
A coding agent program, such as Claude Code, running in a terminal, with a state of idle, running, waiting or done.
_Avoid_: Bot, assistant

## Orchestration

**Orchestrator**:
The one Claude Code session, global to the app, that starts workers, follows their progress and talks to them on the user's behalf.
_Avoid_: Manager, lead, coordinator

**Worker**:
An agent in its own worktree that belongs to the orchestrator, which may message, interrupt or stop it.
_Avoid_: Child, subagent, teammate

**Inbox**:
The single place that lists the pending questions, permission prompts and approvals of every agent in Kelpie, where the user answers them.
_Avoid_: Queue, notifications

**Approval**:
A request that the orchestrator raises in the inbox before a worker moves on, which only the user can grant or refuse.
_Avoid_: Gate, sign-off, checkpoint

**Workflow**:
A user-written skill that tells the orchestrator how to take a worker through a kind of task, for example plan, stories, work and review.
_Avoid_: Pipeline, recipe, template

**Step**:
The named stage of its workflow that a worker is in, as the orchestrator last reported it.
_Avoid_: Phase, stage, task
