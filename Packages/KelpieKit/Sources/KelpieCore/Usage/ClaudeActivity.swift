import Foundation

/// Tokens of one model in one folder during one hour, from Claude Code's session files.
public struct TokenUse: Codable, Sendable, Equatable {
    public var hour: Date
    public var folder: String
    public var model: String
    public var tokens: Int
    /// The branch Claude Code saw checked out, which outlives a removed worktree.
    public var branch: String?

    public init(hour: Date, folder: String, model: String, tokens: Int, branch: String? = nil) {
        self.hour = hour
        self.folder = folder
        self.model = model
        self.tokens = tokens
        self.branch = branch
    }
}

public protocol ClaudeActivityReading: Sendable {
    func uses(since: Date) async -> [TokenUse]
}

public struct ClaudeActivity: Sendable, Equatable {
    public static let topCount = 5
    public static let branchCount = 3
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

    /// Where a folder belongs: its repository and, when known, the branch checked out there.
    public struct Place: Sendable, Hashable {
        public var repo: String
        public var branch: String?

        public init(repo: String, branch: String? = nil) {
            self.repo = repo
            self.branch = branch
        }
    }

    public struct Project: Codable, Sendable, Equatable, Identifiable {
        public var name: String
        public var tokens: Int
        public var branches: [Share]

        public init(name: String, tokens: Int, branches: [Share] = []) {
            self.name = name
            self.tokens = tokens
            self.branches = branches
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
    public let projects: [Project]
    public let models: [Share]
    public let cells: [Cell]

    /// Projects and models cover the uses since `since`. The grid covers every use given.
    public init(uses: [TokenUse], since: Date, calendar: Calendar, place: (String) -> Place) {
        let recent = uses.filter { $0.hour >= since }
        total = recent.reduce(0) { $0 + $1.tokens }
        projects = Self.projects(recent.map { use in
            var found = place(use.folder)
            if let branch = use.branch, !branch.isEmpty, branch != "HEAD" { found.branch = branch }
            return (found, use.tokens)
        })
        models = Self.shares(recent.map { (ModelName.display($0.model), $0.tokens) }, top: Self.topCount)
        var grid = Array(repeating: Array(repeating: 0, count: 24), count: 7)
        for use in uses {
            let parts = calendar.dateComponents([.weekday, .hour], from: use.hour)
            guard let weekday = parts.weekday, let hour = parts.hour else { continue }
            grid[(weekday - calendar.firstWeekday + 7) % 7][hour] += use.tokens
        }
        cells = grid.enumerated().flatMap { day, hours in hours.enumerated().map { hour, tokens in Cell(day: day, hour: hour, tokens: tokens) } }
    }

    private static func projects(_ pairs: [(Place, Int)]) -> [Project] {
        var repos: [String: [Place: Int]] = [:]
        for (place, tokens) in pairs {
            repos[place.repo, default: [:]][place, default: 0] += tokens
        }
        let ranked = shares(repos.map { repo, places in (repo, places.values.reduce(0, +)) }, top: topCount)
        return ranked.map { share in
            let places = repos[share.name] ?? [:]
            let branches = shares(places.compactMap { place, tokens in place.branch.map { ($0, tokens) } }, top: branchCount)
            return Project(name: share.name, tokens: share.tokens, branches: branches)
        }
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
    /// A worktree or project folder reads as its project and branch. A removed worktree under `workspaces` reads as the project
    /// folder it sat in, and anything else as its last folder.
    func activityPlace(of folder: String, workspaces: String) -> ClaudeActivity.Place {
        let found = space(containing: folder)
        let name = project(of: found).flatMap { project($0) }?.name
        switch found {
        case let .worktree(path):
            let leaf = URL(fileURLWithPath: path).lastPathComponent
            let branch = worktree(of: found)?.branch ?? leaf
            return name.map { ClaudeActivity.Place(repo: $0, branch: branch) } ?? ClaudeActivity.Place(repo: leaf)
        case .project:
            return ClaudeActivity.Place(repo: name ?? URL(fileURLWithPath: folder).lastPathComponent, branch: worktree(of: found)?.branch)
        case .orchestrator, .scratchpad:
            let inside = folder.hasPrefix(workspaces + "/") ? folder.dropFirst(workspaces.count + 1).split(separator: "/") : []
            if inside.count >= 2 { return ClaudeActivity.Place(repo: String(inside[0]), branch: String(inside[1])) }
            return ClaudeActivity.Place(repo: URL(fileURLWithPath: folder).lastPathComponent)
        }
    }
}
