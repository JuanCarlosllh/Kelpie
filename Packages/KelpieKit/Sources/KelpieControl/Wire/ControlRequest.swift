import KelpieCore

public enum ControlRequest: Codable, Sendable, Equatable {
    case ping
    case state
    case commands
    case invoke(id: CommandID, arguments: [String: String])
    case screenshot(window: Int?)
    case terminalText(terminal: TerminalID?, lines: Int?)
    /// Stays open until the orchestrator has an event or the caller leaves, far past the deadline of other requests.
    case wait
    /// Whether a wait runs or just answered, so the orchestrator's stop hook can tell it to start one.
    case listening
}

public extension ControlRequest {
    var staysOpen: Bool {
        self == .wait
    }
}
