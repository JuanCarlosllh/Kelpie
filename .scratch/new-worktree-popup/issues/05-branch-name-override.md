# 05: Branch name override

**What to build:** The user sets a branch name that differs from the worktree's name. The sheet gains an Advanced disclosure group, closed by default, with a Branch name field. `worktree.create` gains `branch=NAME`, which overrides the branch that `name` or `issue` gives while the folder still follows them. See "Command" and "Form model" in the spec.

**Blocked by:** 01: Native sheet with Smart and Name

**Status:** done

- [x] `branch` overrides the new branch for `name` and `issue`, and the folder still follows `name` or the issue.
- [x] The override goes through the same git name checks and branch-conflict check as any new branch.
- [x] Advanced is a disclosure group closed by default.
- [x] Branch name's placeholder shows the branch Kelpie would use, updating with the source field.
- [x] Branch name applies the same character filtering as Name.
- [x] An empty Branch name sends no `branch` argument.
- [x] Request parsing, git adapter and form model tests cover the override, the folder and the placeholder.
- [x] The worktrees feature doc describes `branch`.
