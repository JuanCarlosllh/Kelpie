import Foundation

/// `browser.open` adds a tab in the selected space, in `pane`, or beside the terminal `beside` as a review would.
public struct BrowserOpenRequest: Equatable, Sendable {
    public let url: URL?
    public let pane: PaneID?
    public let beside: TabID?

    public init(arguments: [String: String]) throws(CommandError) {
        var rest = arguments
        pane = try rest.takeID("pane").map(PaneID.init)
        beside = try rest.takeID("beside").map(TabID.init)
        try rest.rejectUnknown(allowing: "url")
        guard pane == nil || beside == nil else { throw .invalidArguments("pass pane or beside, not both") }
        url = try rest["url"].map(BrowserOpenRequest.page)
    }

    /// An extension's page opens only in a view of its extension, which the window builds while the extension runs.
    static func page(_ text: String) throws(CommandError) -> URL {
        if let url = URL(string: text), ExtensionPage.id(of: url) != nil { return url }
        return try address(text)
    }

    static func address(_ text: String) throws(CommandError) -> URL {
        guard let url = BrowserAddress.url(from: text) else { throw .invalidArguments("url must be an http or https address") }
        return url
    }
}

public struct BrowserLoadRequest: Equatable, Sendable {
    public let tab: TabID?
    public let url: URL

    public init(arguments: [String: String]) throws(CommandError) {
        var rest = arguments
        let text = rest.removeValue(forKey: "url")
        tab = try TerminalID.target(in: rest)
        guard let text else { throw .invalidArguments("url is required") }
        url = try BrowserOpenRequest.address(text)
    }
}
