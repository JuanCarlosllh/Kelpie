import Foundation

/// Tokens of one model in one folder during one hour, from Claude Code's session files.
public struct TokenUse: Codable, Sendable, Equatable {
    public var hour: Date
    public var folder: String
    public var model: String
    public var tokens: Int

    public init(hour: Date, folder: String, model: String, tokens: Int) {
        self.hour = hour
        self.folder = folder
        self.model = model
        self.tokens = tokens
    }
}

public protocol ClaudeActivityReading: Sendable {
    func uses(since: Date) async -> [TokenUse]
}

public struct ClaudeActivity: Sendable, Equatable {
    public static let topCount = 5
    public static let gridDays = 28

    public struct Share: Codable, Sendable, Equatable, Identifiable {
        public var name: String
        public var tokens: Int

        public init(name: String, tokens: Int) {
            self.name = name
            self.tokens = tokens
        }

        public var id: String {
            name
        }
    }

    public struct Cell: Sendable, Hashable {
        /// 0 is the first day of the week in the calendar's locale.
        public var day: Int
        public var hour: Int
        public var tokens: Int

        public init(day: Int, hour: Int, tokens: Int) {
            self.day = day
            self.hour = hour
            self.tokens = tokens
        }
    }

    public let total: Int
    public let folders: [Share]
    public let models: [Share]
    public let cells: [Cell]

    /// Folders and models cover the uses since `since`. The grid covers every use given.
    public init(uses: [TokenUse], since: Date, calendar: Calendar, name: (String) -> String) {
        let recent = uses.filter { $0.hour >= since }
        total = recent.reduce(0) { $0 + $1.tokens }
        folders = Self.shares(recent.map { (name($0.folder), $0.tokens) }, top: Self.topCount)
        models = Self.shares(recent.map { (ModelName.display($0.model), $0.tokens) }, top: Self.topCount)
        var grid = Array(repeating: Array(repeating: 0, count: 24), count: 7)
        for use in uses {
            let parts = calendar.dateComponents([.weekday, .hour], from: use.hour)
            guard let weekday = parts.weekday, let hour = parts.hour else { continue }
            grid[(weekday - calendar.firstWeekday + 7) % 7][hour] += use.tokens
        }
        cells = grid.enumerated().flatMap { day, hours in hours.enumerated().map { hour, tokens in Cell(day: day, hour: hour, tokens: tokens) } }
    }

    private static func shares(_ pairs: [(String, Int)], top: Int) -> [Share] {
        var sums: [String: Int] = [:]
        for (name, tokens) in pairs {
            sums[name, default: 0] += tokens
        }
        let unsorted: [Share] = sums.map { name, tokens in Share(name: name, tokens: tokens) }
        let sorted = unsorted.sorted { (left: Share, right: Share) -> Bool in
            left.tokens == right.tokens ? left.name < right.name : left.tokens > right.tokens
        }
        guard sorted.count > top else { return sorted }
        let rest = sorted.dropFirst(top - 1).reduce(0) { (sum: Int, share: Share) in sum + share.tokens }
        return Array(sorted.prefix(top - 1)) + [Share(name: "Other", tokens: rest)]
    }
}

public enum ModelName {
    /// `claude-opus-5-5` reads Opus 5.5 and `claude-sonnet-4-5-20250929` reads Sonnet 4.5.
    public static func display(_ id: String) -> String {
        let parts = id.split(separator: "-").filter { $0 != "claude" && !($0.count == 8 && $0.allSatisfy(\.isNumber)) }
        var words: [String] = []
        for part in parts {
            if part.allSatisfy(\.isNumber), let last = words.last, last.last?.isNumber == true {
                words[words.count - 1] = "\(last).\(part)"
            } else {
                words.append(part.allSatisfy(\.isNumber) ? String(part) : part.capitalized)
            }
        }
        return words.isEmpty ? id : words.joined(separator: " ")
    }
}

public extension Workspace {
    /// A worktree reads as its project and folder, a project folder as its name, and anything else as its last folder.
    func activityName(of folder: String) -> String {
        let found = space(containing: folder)
        let name = project(of: found).flatMap { project($0) }?.name
        switch found {
        case let .worktree(path):
            let leaf = URL(fileURLWithPath: path).lastPathComponent
            return name.map { "\($0) · \(leaf)" } ?? leaf
        case .project:
            return name ?? URL(fileURLWithPath: folder).lastPathComponent
        case .scratchpad:
            return URL(fileURLWithPath: folder).lastPathComponent
        }
    }
}
