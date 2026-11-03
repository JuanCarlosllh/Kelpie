import AppKit
import KelpieCore

@MainActor
final class TabContents {
    private var contents: [TabID: any TabContent] = [:]

    func add(_ content: any TabContent, as id: TabID) {
        contents[id] = content
    }

    func content(of id: TabID) -> (any TabContent)? {
        contents[id]
    }

    func all<Content: TabContent>(_: Content.Type) -> [Content] {
        contents.values.compactMap { $0 as? Content }
    }

    func views(of ids: [TabID]) -> [TabID: NSView] {
        ids.reduce(into: [:]) { views, id in views[id] = contents[id]?.view }
    }

    func look(of id: TabID) -> TabLook? {
        contents[id]?.look
    }

    func text(of id: TabID) throws(TerminalError) -> String {
        guard let content = contents[id] else { throw .unknown(id) }
        return try content.text()
    }

    /// The view leaves the stack here, so no kind can leave one behind.
    func end(_ id: TabID) {
        guard let content = contents.removeValue(forKey: id) else { return }
        content.end()
        content.view.removeFromSuperview()
    }
}
