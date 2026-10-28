public struct TerminalSnapshot: Codable, Sendable, Equatable {
    public let id: TerminalID
    public let window: Int?
    public let title: String
    public let workingDirectory: String
    public let exitCode: UInt32?
    public let isFocused: Bool

    public init(id: TerminalID, window: Int?, title: String, workingDirectory: String, exitCode: UInt32?, isFocused: Bool) {
        self.id = id
        self.window = window
        self.title = title
        self.workingDirectory = workingDirectory
        self.exitCode = exitCode
        self.isFocused = isFocused
    }
}
