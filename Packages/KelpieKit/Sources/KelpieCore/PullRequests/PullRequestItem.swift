/// What `pullRequest.open` opens: the pull request, one of its checks, threads or comments by ID, or a link in a comment.
/// A number picks another pull request of the space's task in place of its branch's.
public enum PullRequestItem: Equatable, Sendable {
    case page
    case check(String)
    case thread(String)
    case comment(String, link: String?)

    public static func target(in arguments: [String: String]) throws(CommandError) -> PullRequestTarget {
        try arguments.rejectUnknown(allowing: "space", "number", "check", "thread", "comment", "link")
        let space = try arguments["space"].map { _ throws(CommandError) in try Space.target(in: arguments.filter { $0.key == "space" }) }
        let number = try arguments["number"].map { text throws(CommandError) in
            guard let number = Int(text), number > 0 else { throw .invalidArguments("number needs a pull request number") }
            return number
        }
        let named = ["check", "thread", "comment"].filter { arguments[$0] != nil }
        guard named.count <= 1 else { throw .invalidArguments("pass only one of check, thread or comment") }
        guard named.allSatisfy({ arguments[$0]?.isEmpty == false }) else { throw .invalidArguments("check, thread and comment need an ID") }
        if let link = arguments["link"] {
            guard let comment = arguments["comment"] else { throw .invalidArguments("link needs a comment") }
            guard !link.isEmpty else { throw .invalidArguments("link needs a URL") }
            return PullRequestTarget(space: space, number: number, item: .comment(comment, link: link))
        }
        let item: PullRequestItem = if let check = arguments["check"] {
            .check(check)
        } else if let thread = arguments["thread"] {
            .thread(thread)
        } else if let comment = arguments["comment"] {
            .comment(comment, link: nil)
        } else {
            .page
        }
        return PullRequestTarget(space: space, number: number, item: item)
    }
}

public struct PullRequestTarget: Equatable, Sendable {
    public let space: Space?
    public let number: Int?
    public let item: PullRequestItem
}
