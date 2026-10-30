import Foundation

public struct SessionRecord: Codable, Equatable, Sendable {
    public let id: SessionID
    public let version: UInt16
    public let hostPID: Int32
    public let childPID: Int32
    public let started: Date
    public let folder: String
    public let command: String?

    public init(id: SessionID, version: UInt16, hostPID: Int32, childPID: Int32, started: Date, folder: String, command: String?) {
        self.id = id
        self.version = version
        self.hostPID = hostPID
        self.childPID = childPID
        self.started = started
        self.folder = folder
        self.command = command
    }
}

public extension SessionRecord {
    static func socketPath(in folder: String, id: SessionID) -> String {
        "\(folder)/\(id.rawValue).sock"
    }

    static func recordPath(in folder: String, id: SessionID) -> String {
        "\(folder)/\(id.rawValue).json"
    }
}
