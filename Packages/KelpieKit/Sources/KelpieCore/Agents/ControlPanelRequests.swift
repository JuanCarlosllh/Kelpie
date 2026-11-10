/// A missing argument keeps its current value, and an empty `hidden` shows every project.
public struct ControlPanelFilterRequest: Equatable, Sendable {
    public let query: String?
    public let hidden: Set<ProjectID>?

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "text", "hidden")
        query = arguments["text"]
        guard let list = arguments["hidden"] else {
            hidden = nil
            return
        }
        var ids: Set<ProjectID> = []
        for word in list.split(separator: ",") {
            guard let number = Int(word.trimmingCharacters(in: .whitespaces)) else {
                throw .invalidArguments("hidden must list project IDs from kelpie state, such as hidden=1,3")
            }
            ids.insert(ProjectID(rawValue: number))
        }
        hidden = ids
    }

    public func applied(to filter: BoardFilter) -> BoardFilter {
        BoardFilter(query: query ?? filter.query, hidden: hidden ?? filter.hidden)
    }
}

public struct ControlPanelLanesRequest: Equatable, Sendable {
    public let lanes: BoardLanes

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "by")
        guard let value = arguments["by"], let lanes = BoardLanes(rawValue: value) else {
            throw .invalidArguments("by must be none or project")
        }
        self.lanes = lanes
    }
}
