public struct OrchestratorSnapshot: Codable, Sendable, Equatable {
    public let isSelected: Bool
    public let folder: String
    public let socket: String
    public let terminals: [TerminalID]

    public init(isSelected: Bool, folder: String, socket: String, terminals: [TerminalID]) {
        self.isSelected = isSelected
        self.folder = folder
        self.socket = socket
        self.terminals = terminals
    }
}
