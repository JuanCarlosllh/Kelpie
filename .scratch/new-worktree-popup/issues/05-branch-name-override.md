# 05: Branch name override

**What to build:** The user sets a branch name that differs from the worktree's name. The sheet gains an Advanced disclosure group, closed by default, with a Branch name field. `worktree.create` gains `branch=NAME`, which overrides the branch that `name` or `issue` gives while the folder still follows them. See "Command" and "Form model" in the spec.

**Blocked by:** 01: Native sheet with Smart and Name

**Status:** ready-for-agent

- [ ] `branch` overrides the new branch for `name` and `issue`, and the folder still follows `name` or the issue.
- [ ] The override goes through the same git name checks and branch-conflict check as any new branch.
- [ ] Advanced is a disclosure group closed by default.
- [ ] Branch name's placeholder shows the branch Kelpie would use, updating with the source field.
- [ ] Branch name applies the same character filtering as Name.
- [ ] An empty Branch name sends no `branch` argument.
- [ ] Request parsing, git adapter and form model tests cover the override, the folder and the placeholder.
- [ ] The worktrees feature doc describes `branch`.
