import KelpieCore

extension MainWindow {
    func moveProject(_ request: ProjectMoveRequest) throws {
        guard model.projectOrder == .manual else {
            throw CommandError.invalidArguments("the sidebar sorts projects by \(model.projectOrder.title.lowercased()), so run sidebar.sort mode=manual first")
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
}
