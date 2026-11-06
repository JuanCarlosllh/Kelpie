/// What `issue.open` opens: the issue, a related issue the section shows, a comment, or a link in the description or a comment.
public enum IssueItem: Equatable, Sendable {
    case page
    case issue(String)
    case comment(String, link: String?)
    case link(String)

    public static func target(in arguments: [String: String]) throws(CommandError) -> (space: Space?, item: IssueItem) {
        try arguments.rejectUnknown(allowing: "space", "issue", "comment", "link")
        let space = try arguments["space"].map { _ throws(CommandError) in try Space.target(in: arguments.filter { $0.key == "space" }) }
        guard arguments["issue"] == nil || (arguments["comment"] == nil && arguments["link"] == nil) else {
            throw .invalidArguments("pass issue without comment or link")
        }
        guard ["issue", "comment", "link"].allSatisfy({ arguments[$0]?.isEmpty != true }) else {
            throw .invalidArguments("issue, comment and link need a value")
        }
        if let issue = arguments["issue"] { return (space, .issue(issue)) }
        if let comment = arguments["comment"] { return (space, .comment(comment, link: arguments["link"])) }
        if let link = arguments["link"] { return (space, .link(link)) }
        return (space, .page)
    }
}
