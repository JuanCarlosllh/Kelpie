import Foundation

/// `markdown.open` takes what `file.open` takes, and a heading to scroll to.
public struct MarkdownOpenRequest: Equatable, Sendable {
    public let file: FileOpenRequest
    public let heading: String?

    public init(arguments: [String: String], home: String) throws(CommandError) {
        var rest = arguments
        heading = MarkdownLink.anchor(rest.removeValue(forKey: "heading"))
        file = try FileOpenRequest(arguments: rest, home: home)
    }
}

/// `markdown.follow` runs a link of a reader. The reader checks that it shows the link, so the socket never opens a URL it was handed.
public struct MarkdownFollowRequest: Equatable, Sendable {
    public let tab: TabID?
    public let link: URL

    public init(arguments: [String: String]) throws(CommandError) {
        var rest = arguments
        let link = rest.removeValue(forKey: "link")
        tab = try TerminalID.target(in: rest)
        guard let link, !link.isEmpty else { throw .invalidArguments("link is required") }
        guard let url = URL(string: link) else { throw .invalidArguments("link must be a URL") }
        self.link = url
    }
}
