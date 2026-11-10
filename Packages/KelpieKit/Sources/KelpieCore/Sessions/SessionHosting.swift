public enum SessionHostsError: Error, Equatable, CustomStringConvertible {
    case locked(folder: String)
    case insecureFolder(String)
    case system(operation: String, errno: Int32)

    public var description: String {
        switch self {
        case let .locked(folder): "another Kelpie already serves the sessions in \(folder)"
        case let .insecureFolder(folder): "the sessions folder \(folder) must be owned by you with mode 0700"
        case let .system(operation, errno): "\(operation) failed with errno \(errno)"
        }
    }
}

@MainActor
public protocol SessionHosting: AnyObject {
    /// The launch Ghostty runs in the tab: the relay that connects to the session or starts its host.
    func relay(_ launch: TerminalLaunch, session: SessionID) -> TerminalLaunch
    func running() -> [SessionRecord]
    func end(_ id: SessionID)
    /// Follows the agent and the foreground program of a session until `unwatch`.
    func watch(_ session: SessionID, update: @escaping @MainActor @Sendable (SessionUpdate) -> Void)
    func unwatch(_ session: SessionID)
    /// Types the answer through the watched session, whose host drops it unless the agent still waits on that question.
    func answer(_ session: SessionID, _ answer: AgentAnswer)
    /// Sends the orchestrator's text, interrupt or stop through the watched session, whose host drops it unless the agent is still as the app saw it.
    func steer(_ session: SessionID, _ steer: AgentSteer)
}
