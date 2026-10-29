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
}

public extension ControlFailure {
    init(_ error: TerminalError) {
        self = switch error {
        case let .unknown(id): .unknownTerminal(id: id)
        case .noTerminal: .noTerminal
        case .launchFailed: .commandFailed(reason: "the terminal could not be started, see scripts/logs.sh")
        case .unavailable: .commandFailed(reason: "the terminal engine is unavailable, see scripts/logs.sh")
        case .terminating: .commandFailed(reason: "Kelpie is quitting")
        case .spaceRemoved: .commandFailed(reason: "the project was removed")
        }
    }
}
