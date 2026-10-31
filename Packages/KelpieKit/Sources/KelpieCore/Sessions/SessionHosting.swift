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
    /// Follows the agent status of a session until `unwatchAgent`. A nil update means no agent, or no host right now.
    func watchAgent(of session: SessionID, update: @escaping @MainActor @Sendable (AgentStatus?) -> Void)
    func unwatchAgent(of session: SessionID)
}
