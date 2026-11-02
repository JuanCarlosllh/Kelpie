import KelpieCore

extension MainWindow {
    func moveProject(_ request: ProjectMoveRequest) throws {
        var next = workspace
        try next.move(request.project, to: request.index)
        try store.commit(next, to: &workspace)
        sync()
    }
}
