/// A tab that is not a terminal: its kind and what that kind needs to open it again, such as a path or a URL.
public struct SavedDocument: Codable, Equatable, Sendable {
    public let id: TabID
    public let kind: TabKind
    public internal(set) var location: String
    /// A preview tab shows the next file opened the same way, until it is kept.
    public internal(set) var isPreview: Bool?

    public init(id: TabID, kind: TabKind, location: String, isPreview: Bool? = nil) {
        self.id = id
        self.kind = kind
        self.location = location
        self.isPreview = isPreview
    }
}
