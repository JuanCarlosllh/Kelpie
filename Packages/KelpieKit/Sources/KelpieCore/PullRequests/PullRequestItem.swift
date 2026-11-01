/// What `pullRequest.open` opens: the pull request, or one of its checks or threads by ID.
public enum PullRequestItem: Equatable, Sendable {
    case page
    case check(String)
    case thread(String)

    public static func target(in arguments: [String: String]) throws(CommandError) -> (space: Space?, item: PullRequestItem) {
        try arguments.rejectUnknown(allowing: "space", "check", "thread")
        let space = try arguments["space"].map { _ throws(CommandError) in try Space.target(in: arguments.filter { $0.key == "space" }) }
        switch (arguments["check"], arguments["thread"]) {
        case (nil, nil): return (space, .page)
        case (_?, _?): throw .invalidArguments("pass check or thread, not both")
        case (""?, nil), (nil, ""?): throw .invalidArguments("check and thread need an ID")
        case let (check?, nil): return (space, .check(check))
        case let (nil, thread?): return (space, .thread(thread))
        }
    }
}
