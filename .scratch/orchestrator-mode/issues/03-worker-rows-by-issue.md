# 03: Worker rows named by issue, with Jira and pull request chips

**What to build:** each worker row leads with its Jira key and summary, read from the branch as the sidebar does, and falls back to the branch. The Jira issue and the pull request become one-click chips on the row.

**Blocked by:** none

**Status:** done

- [x] A row with an issue shows the key and summary first, then the project, branch, workflow and step.
- [x] A row without an issue shows the branch first and no Jira chip.
- [x] The Jira chip shows the issue's status and runs `jiraIssue.open` for the worktree's space.
- [x] The pull request chip shows the number, `open`, `merged` or `closed`, and the checks, and runs `pullRequest.open`.
- [x] Merged uses the purple of merged pull requests, and failed checks differ from passed ones in shape as well as colour.
- [x] The worker record gets no issue field.
- [x] The right-click menu keeps its entries.
- [x] `orchestrator.md` describes the row.
