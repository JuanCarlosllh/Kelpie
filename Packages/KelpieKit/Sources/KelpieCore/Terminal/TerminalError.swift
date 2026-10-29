public enum TerminalError: Error, Equatable {
    case unknown(TerminalID)
    case noTerminal
    case launchFailed
    case unavailable
    case terminating
    case spaceRemoved
    case paneRemoved
}

extension TerminalError: CustomStringConvertible {
    public var description: String {
        switch self {
        case let .unknown(id): "no terminal \(id.rawValue)"
        case .noTerminal: "no terminal is selected"
        case .launchFailed: "the terminal could not be started, see scripts/logs.sh"
        case .unavailable: "the terminal engine is unavailable, see scripts/logs.sh"
        case .terminating: "Kelpie is quitting"
        case .spaceRemoved: "the project was removed"
        case .paneRemoved: "the pane was closed"
        }
    }
}
