import KelpieCore

extension MainWindow {
    func moveProject(_ request: ProjectMoveRequest) throws {
        guard model.canReorder else {
            throw CommandError.invalidArguments(
                "projects move only while the sidebar groups by project and sorts manually, "
                    + "so run sidebar.group mode=project and sidebar.sort mode=manual first",
            )
        }
        var next = workspace
        try next.move(request.project, to: request.index)
        try store.commit(next, to: &workspace)
        sync()
    }

    func sortProjects(_ order: ProjectOrder) {
        model.projectOrder = order
        sync()
    }

    func groupProjects(_ grouping: SidebarGrouping) {
        model.groupBy = grouping
        sync()
    }
}
