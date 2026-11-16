# 03: Open an existing branch

**What to build:** The user opens a worktree on a branch that already exists, local or on origin. `worktree.create` gains `existing=BRANCH`. An origin-only branch gets a new local branch that tracks it. The sheet gains a Branch segment whose field suggests branches from the listing of ticket 02. See "Command" and "Git port" in the spec.

**Blocked by:** 02: Start from a base branch

**Status:** done

- [x] `existing` with a local branch adds a worktree on that branch without creating one.
- [x] `existing=origin/NAME` with no local `NAME` creates a local `NAME` that tracks `origin/NAME`.
- [x] A branch checked out in another worktree fails with a new error that names that worktree.
- [x] The folder follows the branch with the same rule as Name.
- [x] Exactly one of `name`, `issue` and `existing` is required, and `base` or `branch` with `existing` fails with a reason.
- [x] The Branch segment suggests local and origin branches, newest first when empty, prefix matches first, each marked local, origin or both.
- [x] Branches checked out elsewhere show as unavailable with the worktree's name and cannot be picked.
- [x] In Branch, Start from is disabled, and Create is enabled only for a listed, available branch.
- [x] Git adapter tests cover a local branch, an origin-only branch with its tracking, and the checked-out refusal.
- [x] Request parsing and form model tests cover `existing`, the conflicting arguments, the disabled controls and the arguments sent.
- [x] The worktrees feature doc describes `existing`.
