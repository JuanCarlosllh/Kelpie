import Foundation

/// A link to something on GitHub that a chip can name in short, as GitHub does: `kelpie#412`, `kelpie@8f3a2c1` or a file.
public struct GitHubReference: Hashable, Sendable {
    public enum Item: Hashable, Sendable {
        case pullRequest(Int)
        case issue(Int)
        case commit(String)
        case file(path: String, line: Int?)
    }

    public let owner: String
    public let repository: String
    public let item: Item

    public init(owner: String, repository: String, item: Item) {
        self.owner = owner
        self.repository = repository
        self.item = item
    }
}

/// A span of a reply that the conversation turns into a chip: a worker it names, or a link by what it points to.
public struct ReplyLink: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case worker(TerminalID)
        case jiraIssue(URL, JiraIssueKey)
        case gitHub(URL, GitHubReference)
        case confluence(URL, title: String)
        case web(URL)
        /// A key written without a link, which reads as an issue only once its tracker knows it.
        case jiraKey(JiraIssueKey)

        public var url: URL? {
            switch self {
            case .worker, .jiraKey: nil
            case let .jiraIssue(url, _), let .gitHub(url, _), let .confluence(url, _), let .web(url): url
            }
        }
    }

    public let range: Range<String.Index>
    public let kind: Kind
}

public enum ReplyLinks {
    /// Links first, so a name inside a link is no mention. A name matches as a whole word in any case, so KEL-1 never matches KEL-12.
    public static func scan(_ text: String, names: [(String, TerminalID)]) -> [ReplyLink] {
        var found = text.matches(of: /https?:\/\/[^\s<>()\[\]"'`]+/).compactMap { match -> ReplyLink? in
            let span = text[match.range].trimmingSuffix { ".,;:!?".contains($0) }
            guard let url = URL(string: String(span)) else { return nil }
            return ReplyLink(range: match.range.lowerBound ..< span.endIndex, kind: kind(of: url))
        }
        for (name, terminal) in names.sorted(by: { $0.0.count > $1.0.count }) where !name.isEmpty {
            for range in ranges(of: name, in: text) where !found.contains(where: { $0.range.overlaps(range) }) {
                found.append(ReplyLink(range: range, kind: .worker(terminal)))
            }
        }
        let keys = (key?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []).compactMap { Range($0.range, in: text) }
        for range in keys where !found.contains(where: { $0.range.overlaps(range) }) {
            if let key = JiraIssueKey(String(text[range])) { found.append(ReplyLink(range: range, kind: .jiraKey(key))) }
        }
        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// What a chip says for a link: an issue's key, a repository and number, a file, a page's title, or the host and path.
    /// A worker's chip says the words that named it, so it has no title here.
    public static func title(of kind: ReplyLink.Kind) -> String? {
        switch kind {
        case .worker: nil
        case let .jiraIssue(_, key), let .jiraKey(key): key.rawValue
        case let .gitHub(_, reference): title(of: reference)
        case let .confluence(_, title): shortened(title)
        case let .web(url): title(of: url)
        }
    }

    private static func title(of reference: GitHubReference) -> String {
        switch reference.item {
        case let .pullRequest(number), let .issue(number): "\(reference.repository)#\(number)"
        case let .commit(hash): "\(reference.repository)@\(hash.prefix(7))"
        case let .file(path, line): shortened((path as NSString).lastPathComponent + (line.map { ":\($0)" } ?? ""))
        }
    }

    private static func shortened(_ title: String) -> String {
        title.count > titleLength ? title.prefix(titleLength - 1) + "…" : title
    }

    /// A link reads as its host and path. A long one keeps its host and last part, so an issue link still shows its key.
    public static func title(of url: URL) -> String {
        let host = [url.host, url.port.map { ":\($0)" }].compactMap(\.self).joined()
        let path = url.path == "/" ? "" : url.path
        let title = host + path
        guard title.count > titleLength else { return title }
        let last = url.lastPathComponent
        let short = "\(host)/…/\(last)"
        return short.count <= titleLength && !last.isEmpty ? short : title.prefix(titleLength - 1) + "…"
    }

    private static let titleLength = 42
    /// A key as a whole word, so a branch such as `feature/OPS-9-fix` names none.
    private static let key = try? NSRegularExpression(pattern: "(?<![A-Za-z0-9_-])[A-Z][A-Z0-9_]+-[1-9][0-9]*(?![A-Za-z0-9_-])")

    public static func kind(of url: URL) -> ReplyLink.Kind {
        let host = url.host?.lowercased() ?? ""
        if host.contains("github"), let reference = gitHub(url) { return .gitHub(url, reference) }
        if host.hasSuffix(".atlassian.net") {
            if url.path.hasPrefix("/wiki/spaces/") { return .confluence(url, title: confluenceTitle(url)) }
            if let link = URLComponents(url: url, resolvingAgainstBaseURL: false), let key = JiraIssueKey.named(by: link) { return .jiraIssue(url, key) }
        }
        return .web(url)
    }

    private static func gitHub(_ url: URL) -> GitHubReference? {
        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.count >= 4 else { return nil }
        let item: GitHubReference.Item? = switch parts[2] {
        case "pull": Int(parts[3]).map { .pullRequest($0) }
        case "issues": Int(parts[3]).map { .issue($0) }
        case "commit": parts[3].wholeMatch(of: /[0-9a-fA-F]{7,40}/) != nil ? .commit(parts[3]) : nil
        case "blob", "tree": parts.count >= 5 ? .file(path: parts[4...].joined(separator: "/"), line: line(in: url.fragment)) : nil
        default: nil
        }
        return item.map { GitHubReference(owner: parts[0], repository: parts[1], item: $0) }
    }

    /// GitHub marks a line as `#L42` and a range as `#L42-L50`, which names its first line.
    private static func line(in fragment: String?) -> Int? {
        fragment.flatMap { $0.prefixMatch(of: /L(\d+)/) }.flatMap { Int($0.1) }
    }

    /// A page's link ends in its title, with plus signs for spaces. A link that ends in the page's number names no title.
    private static func confluenceTitle(_ url: URL) -> String {
        let last = url.lastPathComponent.replacing("+", with: " ")
        return last.contains(where: \.isLetter) ? last : "Confluence page"
    }

    /// Most blocks name no worker, and a plain search says so without building an expression per name.
    private static func ranges(of name: String, in text: String) -> [Range<String.Index>] {
        guard text.range(of: name, options: .caseInsensitive) != nil else { return [] }
        let pattern = "(?<![A-Za-z0-9_-])" + NSRegularExpression.escapedPattern(for: name) + "(?![A-Za-z0-9_-])"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text) }
    }
}

private extension Substring {
    func trimmingSuffix(while drop: (Character) -> Bool) -> Substring {
        var end = endIndex
        while end > startIndex, drop(self[index(before: end)]) { end = index(before: end) }
        return self[startIndex ..< end]
    }
}
