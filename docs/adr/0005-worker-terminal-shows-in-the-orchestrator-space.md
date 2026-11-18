# A worker's terminal shows in the orchestrator space without moving

The orchestrator space has one preview pane that shows the terminal of the worker the user clicks, while that terminal still belongs to its worktree's space. Leaving the orchestrator space on every click broke the feeling of one place to run the work from. Only one space is on screen at a time, so the same terminal can appear in the preview and in its worktree without ever showing twice. The preview is the real terminal, so the user can type into it, and the window layout remembers which worker it shows.

## Considered Options

- **Move the worker's tab into the orchestrator space.** Rejected. The worktree would lose its terminal, and the tab would have to move back when the worker ends or the user goes to the worktree.
- **A read-only copy of the terminal's text.** Rejected. It needs a second terminal view, and the user could not unblock a worker from it.
- **Keep sending the user to the worktree.** Rejected. It is the problem this decision solves. Command-click still does it.

## Consequences

- A space no longer shows only its own terminals. Code that assumes so, such as focus and the selection history, must treat the previewed terminal as a guest of the orchestrator space.
- The preview closes when its worker leaves the list.
