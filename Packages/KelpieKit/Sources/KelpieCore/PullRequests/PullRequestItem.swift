/// What `pullRequest.open` opens: the pull request, one of its checks, threads or comments by ID, or a link in a comment.
public enum PullRequestItem: Equatable, Sendable {
    case page
    case check(String)
    case thread(String)
    case comment(String, link: String?)

    public static func target(in arguments: [String: String]) throws(CommandError) -> (space: Space?, item: PullRequestItem) {
        try arguments.rejectUnknown(allowing: "space", "check", "thread", "comment", "link")
        let space = try arguments["space"].map { _ throws(CommandError) in try Space.target(in: arguments.filter { $0.key == "space" }) }
        let named = ["check", "thread", "comment"].filter { arguments[$0] != nil }
        guard named.count <= 1 else { throw .invalidArguments("pass only one of check, thread or comment") }
        guard named.allSatisfy({ arguments[$0]?.isEmpty == false }) else { throw .invalidArguments("check, thread and comment need an ID") }
        if let link = arguments["link"] {
            guard let comment = arguments["comment"] else { throw .invalidArguments("link needs a comment") }
            guard !link.isEmpty else { throw .invalidArguments("link needs a URL") }
            return (space, .comment(comment, link: link))
        }
        if let check = arguments["check"] { return (space, .check(check)) }
        if let thread = arguments["thread"] { return (space, .thread(thread)) }
        if let comment = arguments["comment"] { return (space, .comment(comment, link: nil)) }
        return (space, .page)
    }
}
