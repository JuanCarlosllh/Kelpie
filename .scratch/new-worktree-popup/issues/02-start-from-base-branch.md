# 02: Start from a base branch

**What to build:** A new worktree's branch starts at a chosen base, by default origin's default branch after a fetch. `worktree.create` gains `base=REF`, a local branch or `origin/NAME`. The git port lists local branches and branches of origin for suggestions, and fetches one named branch of origin. The sheet gains a Start from combo field with branch suggestions. See "Command", "Git port" and "Fetch on create" in the spec.

**Blocked by:** 01: Native sheet with Smart and Name

**Status:** ready-for-agent

- [ ] Without `base`, a new branch starts at origin's default branch, read from origin's HEAD with `main` and then `master` as fallbacks.
- [ ] A base on origin is fetched first, inside the project's busy lock, with the existing fetch timeout.
- [ ] A failed fetch creates the worktree from the last fetched commit, and the command's result carries a note that the sheet shows.
- [ ] A repository without origin starts from the local `main` or `master`, as today.
- [ ] `base` accepts a local branch or `origin/NAME`, and an unknown ref fails with a reason before any folder is made.
- [ ] The new branch has no upstream.
- [ ] The git port lists local branches and branches of origin with their last commit date, upstream and checkout worktree, without fetching.
- [ ] Start from defaults to origin's default branch, suggests branches of the selected project newest first, and filters with prefix matches first.
- [ ] Changing the project reloads the Start from suggestions and resets the base to that project's default.
- [ ] Git adapter tests with a bare origin cover the default base, a chosen local and origin base, the fetch fallback, no origin, the listing and the missing upstream.
- [ ] Request parsing and form model tests cover `base` and the suggestion ranking.
- [ ] The worktrees feature doc describes `base`, the default and the fetch.
