import Foundation

/// A span of a reply that the conversation turns into a chip: a worker it names, a pull request, or another link.
public struct ReplyLink: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case worker(TerminalID)
        case pullRequest(URL, number: Int)
        case web(URL)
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
        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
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

    private static func kind(of url: URL) -> ReplyLink.Kind {
        guard let match = url.path.wholeMatch(of: /\/[^\/]+\/[^\/]+\/pull\/(\d+)\/?/), let number = Int(match.1) else { return .web(url) }
        return .pullRequest(url, number: number)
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
