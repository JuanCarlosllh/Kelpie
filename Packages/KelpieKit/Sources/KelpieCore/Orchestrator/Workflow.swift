/// A skill in the workflows folder. Kelpie reads only its front matter's description, as `docs/adr/0001` decides.
public struct Workflow: Codable, Equatable, Sendable {
    public let name: String
    public let description: String?

    public init(name: String, description: String?) {
        self.name = name
        self.description = description
    }

    /// Claude Code names a plugin's skill by its folder, whatever the front matter's `name` says.
    public init(folder: String, skill: String) {
        let description = FrontMatter(skill)?.value(of: "description")
        self.init(name: folder, description: description?.isEmpty == false ? description : nil)
    }
}

/// The YAML header of a skill, enough to read one scalar: plain, quoted, folded or literal.
struct FrontMatter {
    private let lines: [Substring]

    init?(_ text: String) {
        var all = text.replacing("\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false)
        guard let first = all.first, first.trimmingPrefix("\u{FEFF}").trimmingCharacters(in: .whitespaces) == "---" else { return nil }
        all.removeFirst()
        guard let end = all.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) else { return nil }
        lines = Array(all[..<end])
    }

    func value(of key: String) -> String? {
        guard let start = lines.firstIndex(where: { $0.hasPrefix("\(key):") }) else { return nil }
        let head = lines[start].dropFirst(key.count + 1).trimmingCharacters(in: .whitespaces)
        let rest = lines[(start + 1)...].prefix { $0.first?.isWhitespace == true || $0.isEmpty }
            .map { $0.trimmingCharacters(in: .whitespaces) }
        if head.hasPrefix("|") { return rest.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) }
        if head.hasPrefix(">") { return Self.folded(rest) }
        if head.count >= 2, head.hasPrefix("\""), head.hasSuffix("\"") { return Self.unquoted(head, quote: "\"") }
        if head.count >= 2, head.hasPrefix("'"), head.hasSuffix("'") { return Self.unquoted(head, quote: "'") }
        return Self.folded([head] + rest)
    }

    private static func folded(_ lines: [String]) -> String {
        lines.filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func unquoted(_ text: String, quote: Character) -> String {
        let inner = String(text.dropFirst().dropLast())
        return quote == "'" ? inner.replacing("''", with: "'") : inner.replacing("\\\"", with: "\"")
    }
}
