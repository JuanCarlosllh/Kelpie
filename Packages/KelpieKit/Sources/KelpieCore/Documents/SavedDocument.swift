/// A tab that is not a terminal: its kind and what that kind needs to open it again, such as a path or a URL.
public struct SavedDocument: Codable, Equatable, Sendable {
    public let id: TabID
    public let kind: TabKind
    public let location: String

    public init(id: TabID, kind: TabKind, location: String) {
        self.id = id
        self.kind = kind
        self.location = location
    }
}
