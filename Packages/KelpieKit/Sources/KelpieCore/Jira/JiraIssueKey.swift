import Foundation
import Synchronization

public struct JiraIssueKey: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    public let rawValue: String
    /// A regex literal in a function is parsed again on each call, and the sidebar asks for every branch on each refresh.
    private nonisolated(unsafe) static let whole = /[A-Z][A-Z0-9_]+-[1-9][0-9]*/
    private nonisolated(unsafe) static let inBranch = /(?:^|[^A-Za-z0-9])([A-Z][A-Z0-9_]+-[1-9][0-9]*)(?![0-9])/

    public var description: String { rawValue }

    /// The project a key belongs to, such as `KEL` for `KEL-12`.
    public var project: String {
        String(rawValue[..<(rawValue.lastIndex(of: "-") ?? rawValue.endIndex)])
    }

    public init?(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let match = trimmed.wholeMatch(of: Self.whole) else { return nil }
        rawValue = String(match.output)
    }

    public init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let key = JiraIssueKey(text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "not a Jira issue key"))
        }
        self = key
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public static func < (lhs: JiraIssueKey, rhs: JiraIssueKey) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    private static let knownLimit = 4096
    private static let known = Mutex<[String: [JiraIssueKey]]>([:])

    /// Remembered per branch: a window refresh asks for every branch several times, and the regex took a quarter of it.
    public static func candidates(in branch: String) -> [JiraIssueKey] {
        if let keys = known.withLock({ $0[branch] }) { return keys }
        var seen = Set<JiraIssueKey>()
        let keys = branch.matches(of: inBranch).compactMap { match -> JiraIssueKey? in
            guard let key = JiraIssueKey(String(match.output.1)), seen.insert(key).inserted else { return nil }
            return key
        }
        known.withLock { known in
            if known.count >= knownLimit { known = [:] }
            known[branch] = keys
        }
        return keys
    }

    public init(link: String, site: String) throws(CommandError) {
        var text = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("<"), text.hasSuffix(">"), text.count >= 2 {
            text = String(text.dropFirst().dropLast())
        }
        if let key = JiraIssueKey(text) {
            self = key
            return
        }
        guard let components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = components.host
        else { throw .invalidArguments("give a Jira issue link or key") }
        guard Self.bareHost(host) == Self.bareHost(site) else {
            throw .invalidArguments("the link is not on \(site)")
        }
        guard let key = Self.named(by: components) else { throw .invalidArguments("the link names no Jira issue") }
        self = key
    }

    /// The issue a board's `selectedIssue` names, else the last part of the path that is a key, as in `/browse/KEY`.
    public static func named(by link: URLComponents) -> JiraIssueKey? {
        let selected = link.queryItems?.first { $0.name == "selectedIssue" }?.value
        let fromPath = link.path.split(separator: "/").reversed().lazy.compactMap { JiraIssueKey($0.uppercased()) }.first
        return selected.flatMap { JiraIssueKey($0.uppercased()) } ?? fromPath
    }

    private static func bareHost(_ host: String) -> String {
        var bare = host.lowercased()
        if let colon = bare.firstIndex(of: ":") { bare = String(bare[..<colon]) }
        while bare.hasSuffix(".") { bare.removeLast() }
        return bare
    }
}
