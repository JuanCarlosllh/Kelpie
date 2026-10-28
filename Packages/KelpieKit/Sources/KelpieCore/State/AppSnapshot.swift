import CoreGraphics

public struct AppSnapshot: Codable, Sendable, Equatable {
    public let version: String
    public let windows: [WindowSnapshot]

    public init(version: String, windows: [WindowSnapshot]) {
        self.version = version
        self.windows = windows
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
