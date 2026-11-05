import Foundation

public enum JiraIssueInput: Equatable, Sendable {
    case link(String)
    case key(JiraIssueKey)
    case name

    public static func classify(_ text: String) -> JiraIssueInput {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let key = JiraIssueKey(trimmed) { return .key(key) }
        let isWrapped = trimmed.count >= 2 && trimmed.hasPrefix("<") && trimmed.hasSuffix(">")
        let bare = (isWrapped ? String(trimmed.dropFirst().dropLast()) : trimmed).lowercased()
        return bare.hasPrefix("http://") || bare.hasPrefix("https://") ? .link(trimmed) : .name
    }

    public var isLink: Bool {
        if case .link = self { true } else { false }
    }
}
