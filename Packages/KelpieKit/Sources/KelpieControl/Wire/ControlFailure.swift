import KelpieCore

public enum ControlFailure: Error, Codable, Sendable, Equatable {
    case unknownCommand(id: CommandID)
    case invalidArguments(reason: String)
    case commandFailed(reason: String)
    case malformedRequest(reason: String)
    case noWindow
    case expired
}
