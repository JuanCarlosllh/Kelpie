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
        branch = Self.branch(typed)
    }

    /// A branch of origin opens as the local branch of the same name.
    public init(existing branch: String) throws(CommandError) {
        try self.init(branch.hasPrefix("origin/") ? String(branch.dropFirst("origin/".count)) : branch)
    }

    public static func branch(_ typed: String) -> String {
        typed.trimmingCharacters(in: .whitespacesAndNewlines).replacing(/\s+/, with: "-")
    }

    /// Spaces stay because the branch turns them into dashes.
    public static func typeable(_ text: String) -> String {
        let refused: Set<Unicode.GeneralCategory> = [.control, .lineSeparator, .paragraphSeparator]
        let kept = text.unicodeScalars.filter { !refused.contains($0.properties.generalCategory) && !"~^:?*[\\".unicodeScalars.contains($0) }
        return String(String.UnicodeScalarView(kept))
    }
}
