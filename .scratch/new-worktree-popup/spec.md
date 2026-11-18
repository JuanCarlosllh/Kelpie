# New Worktree sheet: project, base branch, sources and sparse checkout

Status: ready-for-agent

## Problem Statement

The New Worktree prompt asks for one name and nothing else. The new branch always starts at the local `main`, or `master`, with no fetch, so a worktree often starts from a stale commit and the user must rebase before doing anything. The user cannot start a worktree from another branch, such as a release branch. The user cannot open a worktree on a branch that already exists, locally or on origin, for example to review a colleague's branch. Pasting a Jira link or key works, but the user must first find the issue in the browser, because the prompt cannot search Jira. The branch and the folder always share one name, and every worktree checks out the whole repository, which is slow in a large monorepo. Nothing in the prompt suggests anything: the user types every branch and issue by hand.

Orca, another agentic development environment, has a richer Create worktree dialog with a project picker, a base branch, source tabs with suggestions and an Advanced section. The user wants its useful parts in Kelpie, built with native macOS controls and conventions rather than a copy of Orca's look.

## Solution

New Worktree… opens a sheet on the main window titled "New Worktree". It is a standard macOS form with labels on the left and controls on the right:

- **Project**: a pop-up button listing the projects that are git repositories. It starts on the project the user chose New Worktree… from.
- **Start from**: a combo field with branch suggestions, defaulting to origin's default branch, such as `origin/main`. Before creating, Kelpie fetches that branch from origin so the new branch starts at the latest remote commit. If the fetch fails, Kelpie starts at the last fetched commit and says so.
- **Source**: a segmented control with Smart, Branch and Name, and below it one text field whose meaning follows the segment:
  - **Smart**: the user types a Jira key, a Jira link or free text, and Kelpie suggests matching Jira issues. Picking one names the worktree and its branch after the issue, as a pasted link does today. Smart detects the tracker from the input, so GitHub Issues can join later without a new segment.
  - **Branch**: the user picks a local branch or a branch of origin from suggestions. Kelpie opens a worktree on that branch instead of creating one. A branch of origin with no local branch gets a local branch that tracks it. Start from does not apply and is disabled.
  - **Name**: the user types a name. It names the folder and, unless Advanced says otherwise, the new branch.
- **Advanced**, a disclosure group closed by default:
  - **Branch name**: overrides the new branch's name. Its placeholder shows the branch Kelpie would use. It is disabled in Branch mode.
  - **Checkout**: a pop-up button with Full Checkout, the default, and Only Selected Folders. The second shows a token field where the user adds folders of the base, with suggestions. Kelpie then checks out only those folders with git's sparse checkout in cone mode.

The sheet ends with Cancel and Create. Create is the default button, so Return creates and Escape cancels, except while a suggestion list is open, where Return picks the suggestion and Escape closes the list. While Kelpie fetches and creates, the controls are disabled and a progress indicator shows. A failure keeps the sheet open with the reason below the source field.

Every field that can suggest does: Jira issues in Smart, branches in Branch and Start from, and folders in Checkout. Name and Branch name suggest nothing, because they name something new.

The sheet has no agent choice, no Run on choice, no "create more" switch, no parent worktree and no note.

## User Stories

1. As a developer, I want the New Worktree sheet attached to the window with the source field focused, so that I can start typing at once.
2. As a developer, I want the sheet to look and behave like other macOS sheets, so that it feels native and predictable.
3. As a developer, I want to pick the project in the sheet, so that I can create a worktree for another project without going back to the sidebar.
4. As a developer, I want the project pop-up to start on the project I chose New Worktree… from, so that the common case needs no change.
5. As a developer, I want the Start from field to default to origin's default branch, so that new work starts from what the team has merged.
6. As a developer, I want to pick another start branch, local or from origin, with suggestions, so that I can branch off a release or feature branch.
7. As a developer, I want Kelpie to fetch the start branch from origin before creating, so that my branch starts at the latest remote commit.
8. As a developer, I want the worktree still created from the last fetched commit when the fetch fails, with a note saying so, so that working offline is not blocked.
9. As a developer, I want a repository without an origin remote to start from the local main or master, so that local-only repositories keep working as today.
10. As a developer, I want the Start from suggestions to change when I change the project, so that I only see that repository's branches.
11. As a developer, I want to choose between Smart, Branch and Name with a segmented control, so that I can start a worktree the way the task needs.
12. As a developer, I want keyboard shortcuts for the three segments, so that I never need the mouse.
13. As a developer, I want the sheet to open in Smart when Jira is configured and in Name otherwise, so that I never land in a mode that cannot work.
14. As a developer, I want the sheet to remember my last segment while the app runs, so that repeated creations keep my habit.
15. As a developer in Smart, I want to type a Jira key and see the matching issue, so that I can confirm it before creating.
16. As a developer in Smart, I want to type words from an issue's summary and see matching issues, so that I can find an issue without opening Jira.
17. As a developer in Smart, I want each suggestion to show the issue type icon, the key, the summary and the status, so that I can tell similar issues apart.
18. As a developer in Smart, I want a pasted Jira link resolved to its issue, so that the paste flow I already use keeps working.
19. As a developer in Smart, I want suggestions that always match my latest text, so that a slow reply never replaces a newer list.
20. As a developer in Smart, I want a progress indicator while Jira is searched, so that I know Kelpie is working.
21. As a developer in Smart, I want a message with an Open Settings… button when Jira is not configured, so that I can fix it.
22. As a developer in Smart, I want a clear message when Jira fails or rate-limits, so that I know why no suggestions appear.
23. As a developer in Smart, I want Create disabled until an issue is picked or resolved, so that I never create a worktree named after a raw link.
24. As a developer in Smart, I want a key that Jira cannot answer to become the name as typed, so that I am not blocked when Jira is down, as today.
25. As a developer, I want Smart to support GitHub Issues later without a new design, so that the sheet grows with the trackers Kelpie supports.
26. As a developer in Branch, I want to see local branches and branches of origin, so that I can open any branch I know of.
27. As a developer in Branch, I want suggestions filtered anywhere in the name with prefix matches first, so that I find a branch quickly.
28. As a developer in Branch, I want the most recently committed branches first when the field is empty, so that the likely choice is on top.
29. As a developer in Branch, I want each suggestion marked as local, origin, or both, so that I know whether Kelpie will create a tracking branch.
30. As a developer in Branch, I want branches checked out in another worktree shown as unavailable with that worktree's name, so that I do not hit a git refusal.
31. As a developer in Branch, I want picking an origin-only branch to create a local branch that tracks it, so that I can push and pull right away.
32. As a developer in Branch, I want the folder derived from the branch with the same rule as Name, so that folders stay predictable.
33. As a developer in Branch, I want Start from and Branch name disabled, so that I understand they do not apply.
34. As a developer in Branch, I want Create disabled until the text names a listed, available branch, so that I never create a new branch by mistake.
35. As a developer in Name, I want the same character filtering as today, so that git never refuses what I typed.
36. As a developer in Name, I want a pasted Jira link or key to switch to Smart with the text kept, so that my old paste habit still works.
37. As a developer in Name, I want an error before any folder is made when the branch already exists, so that I know to switch to Branch.
38. As a developer, I want to set a branch name that differs from the worktree name, so that I can follow my team's branch prefixes while keeping short folders.
39. As a developer, I want the Branch name placeholder to show the branch Kelpie would use, so that I only type when I want something different.
40. As a developer in Smart, I want Branch name to override the issue's branch while the folder still follows the issue, so that I can shorten a long slug.
41. As a developer, I want Branch name filtered like the Name field, so that git accepts it.
42. As a developer working in a monorepo, I want to check out only some folders, so that the worktree is created faster and uses less disk.
43. As a developer, I want Full Checkout as the default, so that nothing changes unless I ask.
44. As a developer, I want folder suggestions from the start branch's tree, so that I add folders that exist.
45. As a developer, I want each chosen folder shown as a removable token, so that I can review and edit the list.
46. As a developer, I want Create disabled when Only Selected Folders has no folder, so that I never get an empty checkout.
47. As a developer, I want the sparse checkout to apply only to the new worktree, so that the base checkout and other worktrees keep all their files.
48. As a developer, I want the created worktree selected with a terminal open in it, as today, so that I can start working immediately.
49. As a developer, I want the sheet to stay open with the reason when creation fails, so that I can correct the input without retyping it.
50. As a developer, I want Cancel and Escape to close the sheet with no side effects, so that opening it is always safe.
51. As an agent driving Kelpie through the socket, I want `worktree.create` to accept everything the sheet sends, so that I can reproduce any creation.
52. As an agent driving Kelpie through the socket, I want clear errors when I combine arguments that conflict, so that I fix the call instead of guessing.
53. As an agent driving Kelpie through the socket, I want `state` to report a worktree's sparse folders, so that I know which files it holds.
54. As a VoiceOver user, I want every control labelled and every suggestion list reachable, so that I can create worktrees without sight.
55. As a user with Full Keyboard Access, I want Tab to reach every control in visual order, so that the sheet works without a mouse.
56. As a developer, I want my Jira token to stay out of the log, `state` and any command during search, so that search keeps today's guarantees.

## Implementation Decisions

**macOS conventions.** The sheet follows the Human Interface Guidelines instead of Orca's styling:

- It is a window-modal sheet with no close button, sized to its content, with Cancel and Create at the bottom right and Create as the default button.
- It uses a SwiftUI `Form` laid out in columns, with trailing-aligned labels. It uses no custom tab strip, no custom-drawn fields and no keyboard-hint badges.
- The source picker is a segmented control. Project and Checkout are pop-up buttons, Start from is a combo field with suggestions, and the sparse folders are a token field.
- Advanced is a disclosure group, closed by default.
- Colors, fonts and sizes are system ones, so light, dark and Increase Contrast work. Help text uses the secondary label color at the small system size.
- Suggestion lists are native popovers or menus anchored to their field, with arrow keys, Return, Escape and VoiceOver support.

**Command.** `worktree.create` stays the one path for menus, the sheet and the socket. The sheet sends only its arguments, so every creation can be reproduced from the socket.

```
worktree.create [project=N]
  (name=TEXT | issue=LINK|KEY | existing=BRANCH)
  [base=REF] [branch=NAME] [sparse=FOLDERS]
```

- `existing=BRANCH` opens a worktree on a branch that exists. BRANCH is a local branch or `origin/NAME`.
- `base=REF` sets where a new branch starts: a local branch or `origin/NAME`. Without it, the base is origin's default branch, or the local `main` or `master` when the repository has no origin.
- `branch=NAME` overrides the branch that `name` or `issue` would give. The folder still follows `name` or `issue`.
- `sparse=FOLDERS` lists the folders to check out, one per line, because folder names may hold spaces. Without it, the checkout is full.
- Exactly one of `name`, `issue` and `existing` is required. `base` or `branch` with `existing` fails with a reason.

**Request model.** The worktree request gains a third source, an existing branch, plus an optional base, an optional branch override and an optional list of sparse folders. Parsing and validation stay in that KelpieCore type.

**Git port.** The worktree port changes in four ways:

- It lists branches for suggestions: local branches and branches of origin, each with its last commit date, its upstream, and the worktree that has it checked out, if any. Listing reads local refs only and never fetches.
- It lists the folders of a ref's tree for the sparse checkout suggestions, one level at a time as the user types a path.
- Adding a worktree takes what to start from and the checkout. The start is a new branch at a base, an existing local branch, or a branch of origin that gets a new local tracking branch. The checkout is full or a set of folders.
- The fetch of origin's main generalises to fetching one named branch of origin, with the same timeout.

A sparse worktree is added without a checkout, then gets a cone-mode sparse checkout of its folders, then checks out. The sparse settings live in the new worktree's own config, so the base checkout and other worktrees keep every file. A new error covers a branch checked out in another worktree and names that worktree. The branch-conflict check still runs for new branches. Origin's default branch comes from origin's HEAD, falling back to `main` and then `master`. A new branch never gets an upstream.

**Fetch on create.** Creation with a base on origin fetches that branch first, inside the project's busy lock, so it never races other git work on the project. A failed fetch continues from the last fetched commit, and the command's result carries a note that the sheet shows.

**State.** Each worktree in `state` gains `sparseFolders` when its checkout is sparse. Git owns this, so Kelpie reads it with the worktree list.

**Issue search.** The tracker-neutral issue port gains a search that returns suggestions with the key, summary, type icon and status. Jira implements it with `GET /rest/api/3/issue/picker`, which matches both keys and summary text. Searches are debounced, a newer search cancels an older one, and a stale reply never replaces a newer list. Search follows the existing Jira rules: credentials go only to the site, the existing backoff and `Retry-After` handling apply, and requests run only while the app is active. Turning a picked issue into a branch reuses today's Jira branch naming.

**Form model.** A new value type in KelpieCore, in the spirit of the worker start form, holds the sheet's state: the project, the base, the segment, the text of each segment, the picked suggestion, the branch override, the checkout with its folders and the last error. It decides:

- what each text field accepts, applying today's name filtering and keeping links whole,
- when a pasted link or key in Name switches to Smart,
- which controls are disabled in each segment,
- how branch and folder suggestions are filtered and ranked,
- the placeholder of Branch name,
- whether Create is enabled,
- the exact `worktree.create` arguments.

The view only renders this model and feeds it events. Issue suggestions arrive from the tracker, and the model only holds them.

**Sheet.** The `NSAlert` with an accessory field is replaced by a sheet that hosts the SwiftUI form, like the worker start popover hosts its form. The last segment is kept in memory for the app session only. Its wiring goes in a `MainWindow` extension or a helper type, because `MainWindow.swift` is at the SwiftLint length limits.

**Docs.** The worktrees and Jira feature docs change in the same commits as the behaviour. They cover the new arguments, the base default and its fetch, existing branches, the branch override, sparse checkout, `sparseFolders`, the segments and issue search.

## Testing Decisions

A good test drives the public surface and checks what the user or a socket caller would see. Arguments go in and a worktree, its branch and its files come out. Form events go in and enabled controls, placeholders and arguments come out. Tests never inspect private state or mock behaviour, as the repo's conventions require.

Two seams carry the tests:

- **The `worktree.create` command path.** Request parsing is tested in KelpieCore like the existing worktree request and worker start request tests. The git adapter is tested against real repositories from the git test fixture, with a bare repository as origin, like the existing worktree, fetch and removal tests. Cases:
  - the default base is origin's default branch after a fetch,
  - a chosen local or origin base,
  - a failed fetch falls back with a note,
  - no origin falls back to the local main,
  - an existing local branch,
  - an origin-only branch gets a tracking branch,
  - a branch checked out elsewhere is refused with that worktree's name,
  - a branch override with a folder that still follows the name,
  - a sparse worktree holds only its folders while the base keeps every file,
  - branch and folder listings,
  - a new branch has no upstream.
- **The form model.** Tested in KelpieCore like the worker start form tests. Cases:
  - the default segment with and without a tracker,
  - name filtering ported from the current name field tests,
  - a pasted link switching to Smart,
  - controls disabled in Branch,
  - branch and folder suggestion ranking,
  - the Branch name placeholder,
  - Create enablement, including an empty folder list,
  - the exact arguments sent in each segment.

The Jira issue picker reply is tested with the existing Jira wire tests and their JSON fixtures, including the site guard. The debounce and stale-reply rule is tested beside the existing Jira task tests and their fakes. The SwiftUI sheet has no unit tests. It is checked in the running app with `bin/kelpie screenshot` in light and dark appearance, as the repo's UI verification steps describe.

## Out of Scope

- The agent choice. The sheet never starts an agent.
- Run on. Kelpie creates worktrees only on this Mac.
- The "create more" switch.
- Parent worktree, which would need nesting in the sidebar.
- The note.
- The workspace name's emoji button.
- Separate GitHub and Jira segments. Smart covers trackers.
- GitHub Issues in Smart. The search port allows them, but no GitHub tracker is built here.
- Pull requests as a source of a worktree.
- Remotes other than origin, for the base and for existing branches.
- Changing the sparse folders of an existing worktree.
- Fetching all of origin to refresh branch suggestions when the sheet opens.
- Remembering the segment or the base across app launches.

## Further Notes

Orca's Create worktree dialog is the reference for what the sheet offers, not for how it looks. Where Orca uses a custom tab strip, custom dropdowns, a close button or a ⌘↩ hint, Kelpie uses a segmented control, pop-up buttons, Cancel and a default button.
