import AppKit
import KelpieCore

extension MainWindow {
    /// A reader already open only scrolls when a heading is given, so opening it again keeps the place being read.
    func openMarkdown(_ request: MarkdownOpenRequest) throws {
        let id = try openDocument(.markdown, at: request.file.path, pane: request.file.pane)
        if let heading = request.heading { (tabs.content(of: id) as? MarkdownContent)?.scroll(to: heading) }
    }

    /// Only a link the reader shows is followed, so the socket never opens a URL it was handed. A file opens in the reader's pane.
    func followMarkdownLink(_ request: MarkdownFollowRequest) throws {
        let id = try resolve(request.tab)
        guard let reader = tabs.content(of: id) as? MarkdownContent else { throw CommandError.invalidArguments("tab \(id.rawValue) is not a reader") }
        guard reader.links.contains(request.link) else { throw CommandError.invalidArguments("the reader does not show that link") }
        let space = workspace.space(of: id)
        let pane = space.flatMap { workspace.layout(of: $0).pane(of: id)?.id }
        switch MarkdownLink.action(for: request.link, in: reader.path, root: space.flatMap(workspace.reviewRoot(of:))) {
        case let .web(url):
            NSWorkspace.shared.open(url)
        case .top:
            reader.scroll(to: nil)
        case let .heading(anchor):
            reader.scroll(to: anchor)
        case let .markdown(path, anchor):
            try openMarkdown(MarkdownOpenRequest(arguments: Self.arguments(path, pane: pane, heading: anchor), home: NSHomeDirectory()))
        case let .file(path):
            try openFile(FileOpenRequest(arguments: Self.arguments(path, pane: pane), home: NSHomeDirectory()))
        case .nothing:
            break
        }
        sync()
    }

    private static func arguments(_ path: String, pane: PaneID?, heading: String? = nil) -> [String: String] {
        var arguments = ["path": path]
        arguments["pane"] = pane.map { String($0.rawValue) }
        arguments["heading"] = heading
        return arguments
    }
}
