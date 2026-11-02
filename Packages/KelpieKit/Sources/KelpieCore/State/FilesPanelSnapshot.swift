/// What the inspector's Files section shows.
public struct FilesPanelSnapshot: Codable, Sendable, Equatable {
    public let root: String?
    public let query: String
    public let isListing: Bool
    /// Relative to the root in outline order, with a slash after each folder.
    public let rows: [String]
    /// Set while a query filters the list, counting matches beyond the shown limit.
    public let matchCount: Int?
    /// The bundle IDs that Open With offers.
    public let editors: [String]

    public init(root: String?, query: String, isListing: Bool, rows: [String], matchCount: Int?, editors: [String]) {
        self.root = root
        self.query = query
        self.isListing = isListing
        self.rows = rows
        self.matchCount = matchCount
        self.editors = editors
    }
}
