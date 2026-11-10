public extension Workspace {
    func terminal(holding session: SessionID) -> TerminalID? {
        sessions.first { $0.value == session }?.key
    }

    /// The orchestrator's socket has no `state`, so it names a project by its ID, its name or its folder.
    func project(matching text: String) throws(CommandError) -> Project {
        let trimmed = text.count > 1 && text.hasSuffix("/") ? String(text.dropLast()) : text
        if let id = Int(trimmed), let project = project(ProjectID(rawValue: id)) { return project }
        if trimmed.hasPrefix("/") {
            let real = Folder.realPath(trimmed)
            if let project = projects.first(where: { $0.folder == trimmed || $0.folder == real }) { return project }
        }
        let named = projects.filter { $0.name.lowercased() == trimmed.lowercased() }
        if named.count > 1 {
            throw .invalidArguments("\(named.count) projects are named \(trimmed), so pass the folder: \(named.map(\.folder).joined(separator: ", "))")
        }
        guard let project = named.first else {
            let names = projects.isEmpty ? "none" : projects.map(\.name).joined(separator: ", ")
            throw .invalidArguments("no project \(text), the projects are \(names)")
        }
        return project
    }
}
