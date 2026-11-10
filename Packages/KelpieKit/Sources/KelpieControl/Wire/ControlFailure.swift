import KelpieCore

public enum ControlFailure: Error, Codable, Sendable, Equatable {
    case unknownCommand(id: CommandID)
    case invalidArguments(reason: String)
    case commandFailed(reason: String)
    case malformedRequest(reason: String)
    case noWindow
    case expired
    case noTerminal
    case unknownTerminal(id: TerminalID)
    /// The orchestrator's socket was asked for a request or a command that only the main socket answers.
    case orchestratorOnly(request: String)
}

public extension ControlFailure {
    init(_ error: TerminalError) {
        self = switch error {
        case let .unknown(id): .unknownTerminal(id: id)
        case .noTerminal: .noTerminal
        case .launchFailed, .unavailable, .terminating, .spaceRemoved, .paneRemoved, .worktreeDeleting,
             .settingsNotWritten, .running: .commandFailed(reason: error.description)
        }
    }
}
