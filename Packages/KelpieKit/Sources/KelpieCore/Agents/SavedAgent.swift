/// An agent a tab can resume after its host is gone.
public struct SavedAgent: Codable, Equatable, Sendable {
    public let kind: AgentKind
    public let session: String
    public let folder: String?
    public let options: [String]

    public init(kind: AgentKind, session: String, folder: String?, options: [String]) {
        self.kind = kind
        self.session = session
        self.folder = folder
        self.options = options
    }
}
