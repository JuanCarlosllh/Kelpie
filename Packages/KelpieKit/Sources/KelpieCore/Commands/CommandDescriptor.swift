public struct CommandDescriptor: Codable, Sendable, Equatable {
    public let id: CommandID
    public let title: String

    public init(id: CommandID, title: String) {
        self.id = id
        self.title = title
    }
}
