import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func file(_ path: String, _ status: ChangeStatus, _ additions: Int?, _ deletions: Int?) -> FileChange {
    FileChange(path: path, previousPath: nil, status: status, additions: additions, deletions: deletions)
}

private func commit(_ hash: String, _ subject: String, minutesAgo: Double, parents: Int = 1, files: [FileChange] = []) -> BranchCommit {
    BranchCommit(
        hash: hash,
        author: "Kelpie",
        date: now.addingTimeInterval(-minutesAgo * 60),
        parents: (0 ..< parents).map { "p\($0)" },
        subject: subject,
        files: files,
    )
}

struct SourceControlRowsTests {
    private let work = file("Sources/KelpieUI/Section.swift", .modified, 30, 5)
    private let added = file("Sources/KelpieEditor/DiffView.swift", .untracked, 12, 0)
    private let binary = file("Assets/icon.png", .added, nil, nil)

    private func content(
        base: ChangeBase? = ChangeBase(name: "main", mergeBase: "m"),
        problem: ChangeError? = nil,
        operation: GitOperation? = nil,
    ) -> SourceControlContent {
        let changes = SpaceChanges(
            head: "h",
            branch: "feature",
            base: base,
            uncommitted: [added, work],
            commits: [
                commit("9f8e7d6aaaa", "merge main", minutesAgo: 30, parents: 2),
                commit("a1b2c3dbbbb", "add the diff parser", minutesAgo: 150, files: [binary, work]),
            ],
            commitCount: 205,
            branchFiles: base == nil ? [added, work] : [binary, added, work],
            operation: operation,
        )
        return SourceControlContent(changes, problem: problem, now: now)
    }

    @Test func theHeaderComparesTheBranchWithItsBaseAndCountsTheWholeBranch() {
        let header = content().header
        #expect(header.branch == "feature")
        #expect(header.base == "main")
        #expect(header.files == 3)
        #expect(header.additions == 42)
        #expect(header.deletions == 5)
    }

    @Test func aFileRowSplitsItsNameFromItsFolderAndOpensInItsGroupsScope() throws {
        let rows = content().uncommitted.files
        #expect(rows.map(\.name) == ["DiffView.swift", "Section.swift"])
        #expect(rows.map(\.folder) == ["Sources/KelpieEditor", "Sources/KelpieUI"])
        #expect(rows.map(\.letter) == ["?", "M"])
        #expect(rows.allSatisfy { $0.scope == .uncommitted })
        #expect(content().branch.files.allSatisfy { $0.scope == .branch })
        let commitFiles = try #require(content().commits.last?.files)
        #expect(commitFiles.allSatisfy { $0.scope == .commit("a1b2c3dbbbb") })
    }

    @Test func aCommitShowsItsShortHashAgeAndCountsAndAMergeShowsNoFiles() {
        let commits = content().commits
        #expect(commits.map(\.shortHash) == ["9f8e7d6", "a1b2c3d"])
        #expect(commits.map(\.age) == ["30m", "2h"])
        #expect(commits[0].isMerge)
        #expect(commits[0].files.isEmpty)
        #expect(commits[1].additions == 30)
        #expect(commits[1].deletions == 5)
        #expect(content().moreCommits == 203)
    }

    @Test func withoutAMainBranchOnlyUncommittedChangesShowWithANote() {
        let content = content(base: nil)
        #expect(content.header.base == nil)
        #expect(content.branch.files.isEmpty)
        #expect(content.note == "No main or master branch, so only uncommitted changes show.")
    }

    @Test func aProblemAndAnOperationInProgressAreSaid() {
        let content = content(problem: .timedOut, operation: .rebase)
        #expect(content.problem == "Not current: git did not answer in time, see scripts/logs.sh")
        #expect(content.banner == "Rebasing. The lists show the rebase as it stands.")
    }

    @Test(arguments: [(30, 5, 4, 1), (0, 3, 0, 5), (1, 0, 5, 0), (0, 0, 0, 0)])
    func theBarSplitsFiveBlocksByTheCounts(additions: Int, deletions: Int, green: Int, red: Int) {
        let bar = ChangeBar(additions: additions, deletions: deletions)
        #expect(bar.green == green)
        #expect(bar.red == red)
    }
}
