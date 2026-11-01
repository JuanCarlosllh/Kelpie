public struct WorktreeName: Sendable, Equatable {
    private static let maximumLength = 255

    public let folder: String
    /// Git refuses spaces in a branch, so runs of whitespace become dashes and the rest stays as typed.
    public let branch: String

    public init(_ typed: String) throws(CommandError) {
        let folder = typed.lowercased().replacing(/[^a-z0-9._]+/, with: "-").trimmingCharacters(in: ["-", "."])
        guard folder.contains(/[a-z0-9]/) else { throw .invalidArguments("the name needs a letter or a digit") }
        guard folder.utf8.count <= Self.maximumLength else { throw .invalidArguments("the name is too long") }
        self.folder = folder
        branch = typed.trimmingCharacters(in: .whitespacesAndNewlines).replacing(/\s+/, with: "-")
    }
}
