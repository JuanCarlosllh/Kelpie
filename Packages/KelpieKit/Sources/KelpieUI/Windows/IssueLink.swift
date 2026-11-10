import Foundation
import KelpieCore
import KelpieEditor

enum IssueLink {
    /// Everything opens from the details Kelpie fetched, so the socket never opens a URL it was handed.
    /// Relative links resolve against the issue's page, as the section draws them.
    static func url(item: IssueItem, panel: IssuePanel) throws(CommandError) -> URL {
        guard case let .shown(_, summary, details, _) = panel else {
            if case .absent(.scratchpad) = panel { throw .invalidArguments("the Scratchpad has no issue") }
            if case .absent(.orchestrator) = panel { throw .invalidArguments("the Orchestrator has no issue") }
            throw .invalidArguments("this space has no issue")
        }
        let base = summary.url
        switch item {
        case .page:
            guard let url = summary.url else { throw .invalidArguments("this issue has no web page") }
            return url
        case let .issue(key):
            let related = [details?.parent].compactMap(\.self) + (details?.subtasks ?? []) + (details?.links.map(\.issue) ?? [])
            guard let url = related.first(where: { $0.key == key })?.url else { throw .invalidArguments("the section shows no issue \(key)") }
            return url
        case let .comment(id, link):
            return try comment(id, link: link, in: details, base: base)
        case let .link(link):
            return try found(link, in: details?.description ?? "", base: base, place: "the description")
        }
    }

    private static func comment(_ id: String, link: String?, in details: IssueDetails?, base: URL?) throws(CommandError) -> URL {
        guard let comment = details?.comments.first(where: { $0.id == id }) else { throw .invalidArguments("no such comment on this issue") }
        guard let link else {
            guard let url = comment.url else { throw .invalidArguments("this comment has no web page") }
            return url
        }
        return try found(link, in: comment.body, base: base, place: "this comment")
    }

    /// A link opens only when the markdown holds it, after the same rules that drew it.
    private static func found(_ link: String, in markdown: String, base: URL?, place: String) throws(CommandError) -> URL {
        guard let url = CommentMarkdown.links(in: markdown, base: base).first(where: { $0.absoluteString == link }) else {
            throw .invalidArguments("\(place) has no such link")
        }
        return url
    }
}
