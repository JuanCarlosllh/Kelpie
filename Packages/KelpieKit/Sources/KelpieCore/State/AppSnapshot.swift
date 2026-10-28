import CoreGraphics

public struct AppSnapshot: Codable, Sendable, Equatable {
    public let version: String
    public let windows: [WindowSnapshot]
    public let terminals: [TerminalSnapshot]

    public init(version: String, windows: [WindowSnapshot], terminals: [TerminalSnapshot] = []) {
        self.version = version
        self.windows = windows
        self.terminals = terminals.sorted { $0.id < $1.id }
    }
}

public struct WindowSnapshot: Codable, Sendable, Equatable {
    public let number: Int
    public let title: String
    public let isKey: Bool
    public let frame: CGRect

    public init(number: Int, title: String, isKey: Bool, frame: CGRect) {
        self.number = number
        self.title = title
        self.isKey = isKey
        self.frame = frame
    }
}
