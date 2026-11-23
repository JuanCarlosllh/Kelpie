/// What the preview of the orchestrator's space shows: a worker on one of its tabs, the orchestrator's own activity, or nothing.
public enum PreviewRequest: Equatable, Sendable {
    public enum Tab: String, Sendable, CaseIterable {
        case activity, conversation, terminal
    }

    case worker(TerminalID, Tab)
    case orchestrator
    case close

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "terminal", "orchestrator", "tab")
        let tab = try arguments["tab"].map { value throws(CommandError) in
            guard let tab = Tab(rawValue: value) else { throw .invalidArguments("tab must be activity, conversation or terminal") }
            return tab
        }
        switch (arguments["terminal"], arguments["orchestrator"]) {
        case (nil, nil) where tab == nil:
            self = .close
        case (nil, "true") where tab == nil:
            self = .orchestrator
        case let (.some, nil):
            self = try .worker(WorkerTarget(arguments: arguments, allowing: "tab").terminal, tab ?? .activity)
        default:
            throw .invalidArguments("give terminal=N with an optional tab, orchestrator=true alone, or nothing to close the preview")
        }
    }
}
