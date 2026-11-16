# 06: Sparse checkout

**What to build:** The user creates a worktree that checks out only chosen folders. The Advanced group gains a Checkout pop-up with Full Checkout and Only Selected Folders, and a token field with folder suggestions from the base's tree. `worktree.create` gains `sparse=FOLDERS`, one folder per line. Git checks out the folders in cone mode, in the new worktree's own config. `state` reports `sparseFolders`. See "Git port" and "State" in the spec.

**Blocked by:** 02: Start from a base branch, 05: Branch name override

**Status:** ready-for-agent

- [ ] `sparse` creates a worktree that holds only the listed folders and the root files, through a cone-mode sparse checkout.
- [ ] The base checkout and other worktrees keep every file.
- [ ] Without `sparse`, the checkout is full, as today.
- [ ] A folder missing from the base fails with a reason before any folder is made.
- [ ] The git port lists a ref's folders one level at a time for suggestions.
- [ ] Checkout defaults to Full Checkout. Only Selected Folders shows a token field whose suggestions follow the Start from branch.
- [ ] Create is disabled while Only Selected Folders has no folder.
- [ ] `state` reports `sparseFolders` on a sparse worktree, read from git with the worktree list.
- [ ] Git adapter tests cover a sparse worktree, the untouched base and the folder listing. Form model tests cover the tokens, Create enablement and the arguments.
- [ ] The worktrees feature doc describes `sparse` and `sparseFolders`.
