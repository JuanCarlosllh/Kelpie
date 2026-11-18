import Foundation

/// A row matches when each word of the query appears in one of its texts, ignoring case and accents, as Finder's search does.
public struct SidebarSearch: Equatable, Sendable {
    private static let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]

    public let query: String
    public let words: [String]

    public init(_ query: String) {
        self.query = query
        words = query.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    public var isEmpty: Bool {
        words.isEmpty
    }

    public func matches(_ texts: [String]) -> Bool {
        words.allSatisfy { word in texts.contains { $0.range(of: word, options: Self.options) != nil } }
    }

    /// Every occurrence of every word, sorted, with overlapping ones joined so a highlight never draws twice.
    public func ranges(in text: String) -> [Range<String.Index>] {
        let found = words.flatMap { occurrences(of: $0, in: text) }.sorted { $0.lowerBound < $1.lowerBound }
        return found.reduce(into: []) { joined, range in
            if let last = joined.last, range.lowerBound <= last.upperBound {
                joined[joined.count - 1] = last.lowerBound ..< max(last.upperBound, range.upperBound)
            } else {
                joined.append(range)
            }
        }
    }

    private func occurrences(of word: String, in text: String) -> [Range<String.Index>] {
        var found: [Range<String.Index>] = []
        var start = text.startIndex
        while start < text.endIndex, let range = text.range(of: word, options: Self.options, range: start ..< text.endIndex) {
            found.append(range)
            start = range.upperBound
        }
        return found
    }
}

/// Without arguments the field takes the keys, and `query` sets its text, where an empty text drops the filter.
public struct SidebarSearchRequest: Equatable, Sendable {
    public let query: String?

    public init(arguments: [String: String]) throws(CommandError) {
        try arguments.rejectUnknown(allowing: "query")
        query = arguments["query"]
    }
}

public struct SidebarSearchVisibility: Equatable, Sendable {
    public var isShown: Bool

    public init(isShown: Bool) {
        self.isShown = isShown
    }

    public init(values: SettingValues = SettingValues()) {
        let setting = SettingDescriptor.showSidebarSearch
        isShown = (values.effective(setting.key) ?? setting.fallback) == .bool(true)
    }
}

/// Receives the visibility whenever the setting changes.
@MainActor
public protocol SidebarSearchConfiguring: AnyObject {
    func apply(_ visibility: SidebarSearchVisibility)
}
