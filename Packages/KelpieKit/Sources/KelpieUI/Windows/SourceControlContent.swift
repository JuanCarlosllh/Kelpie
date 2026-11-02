import Foundation
import KelpieCore

/// The rows of the Source Control section, built apart from SwiftUI so they can be tested.
struct SourceControlContent: Equatable {
    struct Header: Equatable {
        let branch: String
        let base: String?
        let files: Int
        let additions: Int
        let deletions: Int
    }

    struct File: Equatable, Identifiable {
        let change: FileChange
        let scope: DiffScope

        var id: String {
            "\(scope):\(change.path)"
        }

        var name: String {
            (change.path as NSString).lastPathComponent
        }

        var folder: String {
            (change.path as NSString).deletingLastPathComponent
        }

        var letter: String {
            switch change.status {
            case .added: "A"
            case .modified: "M"
            case .deleted: "D"
            case .renamed: "R"
            case .untracked: "?"
            case .conflicted: "U"
            }
        }
    }

    struct Group: Equatable {
        let files: [File]
        let more: Int
        let additions: Int
        let deletions: Int
    }

    struct Commit: Equatable, Identifiable {
        let hash: String
        let subject: String
        let age: String
        let isMerge: Bool
        let files: [File]
        let additions: Int
        let deletions: Int

        var id: String {
            hash
        }

        var shortHash: String {
            String(hash.prefix(7))
        }
    }

    let header: Header
    let note: String?
    let problem: String?
    let banner: String?
    let uncommitted: Group
    let commits: [Commit]
    let moreCommits: Int
    /// Empty without a base, when it would repeat the uncommitted changes.
    let branch: Group

    init(_ changes: SpaceChanges, problem: ChangeError?, now: Date) {
        let whole = changes.base == nil ? changes.uncommitted : changes.branchFiles
        header = Header(
            branch: changes.branch ?? String(changes.head.prefix(7)),
            base: changes.base?.name,
            files: whole.count,
            additions: whole.reduce(0) { $0 + ($1.additions ?? 0) },
            deletions: whole.reduce(0) { $0 + ($1.deletions ?? 0) },
        )
        note = changes.base == nil ? "No main or master branch, so only uncommitted changes show." : nil
        self.problem = problem.map { "Not current: \($0)" }
        banner = changes.operation.map(Self.banner)
        uncommitted = Self.group(changes.uncommitted, scope: .uncommitted)
        branch = changes.base == nil ? Self.group([], scope: .branch) : Self.group(changes.branchFiles, scope: .branch)
        commits = changes.commits.map { commit in
            let files = commit.files.map { File(change: $0, scope: .commit(commit.hash)) }
            return Commit(
                hash: commit.hash,
                subject: commit.subject,
                age: Self.age(of: commit.date, now: now),
                isMerge: commit.isMerge,
                files: files,
                additions: commit.files.reduce(0) { $0 + ($1.additions ?? 0) },
                deletions: commit.files.reduce(0) { $0 + ($1.deletions ?? 0) },
            )
        }
        moreCommits = max(0, changes.commitCount - changes.commits.count)
    }

    private static func group(_ changes: [FileChange], scope: DiffScope) -> Group {
        let list = ChangeList(changes)
        return Group(
            files: list.files.map { File(change: $0, scope: scope) },
            more: list.more,
            additions: changes.reduce(0) { $0 + ($1.additions ?? 0) },
            deletions: changes.reduce(0) { $0 + ($1.deletions ?? 0) },
        )
    }

    private static func banner(_ operation: GitOperation) -> String {
        switch operation {
        case .rebase: "Rebasing. The lists show the rebase as it stands."
        case .merge: "Merging. Uncommitted changes include what the merge brings."
        case .cherryPick: "Cherry-picking. Uncommitted changes include the picked commit."
        case .revert: "Reverting. Uncommitted changes include the revert."
        case .bisect: "Bisecting. The lists show the commit under test."
        }
    }

    static func age(of date: Date, now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        switch seconds {
        case ..<60: return "now"
        case ..<3600: return "\(Int(seconds / 60))m"
        case ..<86400: return "\(Int(seconds / 3600))h"
        default: return "\(Int(seconds / 86400))d"
        }
    }
}

/// Five blocks split by the counts, as GitHub draws them.
struct ChangeBar: Equatable {
    static let blocks = 5

    let green: Int
    let red: Int

    init(additions: Int, deletions: Int) {
        let total = additions + deletions
        guard total > 0 else {
            green = 0
            red = 0
            return
        }
        green = Int((Double(additions) / Double(total) * Double(Self.blocks)).rounded())
        red = Self.blocks - green
    }
}
