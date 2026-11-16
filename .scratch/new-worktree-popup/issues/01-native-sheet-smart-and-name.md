# 01: Native sheet with Smart and Name

**What to build:** New Worktree… opens a native macOS sheet instead of the alert, with the same results as today. The sheet holds a Project pop-up, a segmented control with Smart and Name, one source field, and Cancel and Create. Smart takes a Jira link or key and resolves it as the paste lookup does today. Name takes a new name with today's character filtering. A KelpieCore form model holds the sheet's state and produces the `worktree.create` arguments, and the SwiftUI view only renders it. See "macOS conventions", "Form model" and "Sheet" in the spec.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] New Worktree… opens a window-modal sheet with a SwiftUI form in columns, trailing-aligned labels, system colors and no close button.
- [ ] The Project pop-up lists the git projects and starts on the project the user chose New Worktree… from. Picking another project creates the worktree there.
- [ ] The segmented control offers Smart and Name, with keyboard shortcuts, and keeps the last segment while the app runs.
- [ ] Smart resolves a Jira link or key to the issue's branch and shows the summary or the reason below the field, as the paste lookup does today. Create stays disabled while the field holds an unresolved link.
- [ ] Name applies today's filtering: refused characters and line breaks are dropped and the caret follows the kept text.
- [ ] A Jira link or key pasted in Name switches to Smart with the text kept.
- [ ] Create is the default button and Escape cancels. During creation the controls are disabled and a progress indicator shows.
- [ ] A failed creation keeps the sheet open with the reason below the source field.
- [ ] The created worktree is selected with a terminal open in it, as today.
- [ ] Form model tests in KelpieCore cover the default segment, the name filtering ported from the current name field tests, the switch to Smart, Create enablement and the exact arguments.
- [ ] The current alert and its accessory field are gone. The wiring lives outside `MainWindow.swift`.
- [ ] The worktrees and Jira feature docs describe the sheet.
- [ ] The sheet is checked in the running app in light and dark appearance with `bin/kelpie screenshot`.
