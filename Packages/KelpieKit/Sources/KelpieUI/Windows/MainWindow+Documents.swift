import KelpieCore

extension MainWindow {
    /// A kind this build does not know, such as one a newer build saved, is dropped.
    static func restoring(
        _ layout: SavedLayout?,
        sessions: any SessionHosting,
        projects: [Project],
        home: String,
        kinds: [any DocumentKind],
    ) -> LayoutRestore? {
        layout?.restoring(
            running: sessions.running(),
            projects: projects,
            home: home,
            documentExists: { document in kinds.contains { $0.kind == document.kind && $0.exists(document.location) } },
            folderExists: Folder.exists,
        )
    }

    func restore(_ document: SavedDocument) {
        guard let kind = documentKinds.first(where: { $0.kind == document.kind }) else { return workspace.detach(document.id) }
        do {
            let content = try kind.open(document.location)
            stack.add(content.view)
            tabs.add(content, as: document.id)
        } catch {
            let kind = document.kind.rawValue
            let id = document.id.rawValue
            Log.layout.error("\(kind, privacy: .public) tab \(id, privacy: .public) was not restored: \(String(describing: error), privacy: .public)")
            workspace.detach(document.id)
        }
    }
}
