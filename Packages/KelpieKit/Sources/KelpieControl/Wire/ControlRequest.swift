import KelpieCore

public enum ControlRequest: Codable, Sendable, Equatable {
    case ping
    case state
    case commands
    case invoke(id: CommandID, arguments: [String: String])
    case screenshot(window: Int?)
    case terminalText(terminal: TerminalID?, lines: Int?)
}
