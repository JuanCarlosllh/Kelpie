# Companion worktrees are observed from file edits

A space gets a companion worktree when an agent running in it completes a file edit inside another space's folder. Nobody declares the link. Orca records a parent when a worktree is created through its command line, but Kelpie wants to show where an agent works, however that worktree came to exist. Agents make worktrees with `git worktree add`, with `claude -w`, or edit a base checkout by mistake, and none of that goes through Kelpie. Kelpie already receives the file path of every edit from the agent's hooks, so observing edits needs no new channel. Today only the orchestrator's terminal can reach the app.

## Considered Options

- **Record the parent at creation, as Orca does.** Rejected. Every terminal would need a socket into the app, and a worktree made by git or by Claude Code would never be linked.
- **Count any tool that touches the folder, reads included.** Rejected. Agents read other repositories for reference, so the fold would fill with noise.
- **Link worktrees whose branches share a Jira issue key.** Rejected. It says the work is related, not that an agent works there, and it misses a base edited by mistake.

## Consequences

- Changes made only through shell commands, such as `sed -i`, scripts or `git commit`, create no link. Usually an edit tool touches the same folder first.
- The link belongs to the home space and is saved across launches, so it outlives the agent that made it. It ends when either space goes away, or when the user unlinks it.
- The orchestrator relies on these links. A worker's pull requests include its companions', and removing a worker removes its quiet companions under the same lost-work rules. A missed link means that pull request does not hold back the removal, and the companion stays behind.
