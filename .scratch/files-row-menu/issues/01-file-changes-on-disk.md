# 01: File changes on disk

**What to build:** the port and adapter that the menu's commands will use to change files, with no UI. KelpieCore gets the protocol for creating a file, creating a folder, renaming, duplicating and trashing, plus the naming rules and name checks. KelpieStore gets the `FileManager` adapter. `MainWindow` receives it and `AppDelegate` wires it. See "A new port for changing files" in the spec.

**Blocked by:** none

**Status:** ready-for-agent

- [ ] Creating a file or folder picks `untitled` or `untitled folder`, then `untitled 2`, and returns the new path.
- [ ] Duplicating gives `name copy.ext`, then `name copy 2.ext`, for files and folders, and returns the new path.
- [ ] Renaming refuses an empty name, a name with a slash, `.` and `..`, and a name that already exists, each with a clear error.
- [ ] Trashing moves the entry to the Trash and fails clearly when the entry is gone.
- [ ] A shared check resolves a path and says whether it lies inside a given root, for the commands of later tickets.
- [ ] The adapter is tested against real temporary folders and the window holds the port.
