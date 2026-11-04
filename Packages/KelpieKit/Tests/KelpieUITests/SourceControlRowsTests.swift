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
        uncommitted: [FileChange]? = nil,
        hasCommits: Bool = true,
    ) -> SourceControlContent {
        let uncommitted = uncommitted ?? [added, work]
        let commits = hasCommits ? [
            commit("9f8e7d6aaaa", "merge main", minutesAgo: 30, parents: 2),
            commit("a1b2c3dbbbb", "add the diff parser", minutesAgo: 150, files: [binary, work]),
        ] : []
        let changes = SpaceChanges(
            head: "h",
            branch: "feature",
            base: base,
            uncommitted: uncommitted,
            commits: commits,
            commitCount: hasCommits ? 205 : 0,
            branchFiles: base == nil || !hasCommits ? uncommitted : [binary, added, work],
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

    @Test func withCommitsTheThreeSectionsShowInOrderWithTheirCounts() {
        let sections = content().sections
        #expect(sections.map(\.kind) == [.uncommitted, .commits, .branch])
        #expect(sections.map(\.title) == ["Uncommitted Changes", "Commits", "Whole Branch"])
        #expect(sections.map(\.count) == [2, 205, 3])
    }

    /// Without commits the merge base is HEAD, so the whole branch would list the uncommitted files a second time.
    @Test func withoutCommitsOnlyTheUncommittedChangesShow() {
        #expect(content(hasCommits: false).sections.map(\.kind) == [.uncommitted])
    }

    @Test func withoutUncommittedChangesThatSectionHides() {
        #expect(content(uncommitted: []).sections.map(\.kind) == [.commits, .branch])
    }

    @Test func withoutABaseOnlyTheUncommittedChangesShow() {
        #expect(content(base: nil).sections.map(\.kind) == [.uncommitted])
    }

    @Test func aBranchWithNothingToShowIsEmpty() {
        #expect(content(uncommitted: [], hasCommits: false).isEmpty)
        #expect(!content().isEmpty)
    }

    @Test(arguments: [(21, 0, "+21"), (0, 1, "−1"), (2, 1, "+2 −1"), (0, 0, "")])
    func countsLeaveOutAZeroSide(additions: Int, deletions: Int, text: String) {
        #expect(SourceControlContent.Counts(additions: additions, deletions: deletions).text == text)
    }

    @Test func aBinaryFileSaysSoInsteadOfCounts() throws {
        let row = try #require(content().commits.last?.files.first)
        #expect(row.counts.text == "binary")
        #expect(row.counts.isBinary)
    }

    @Test func aCommitDetailNamesItsHashAgeAndCountsAndAMergeLeavesOutTheCounts() {
        #expect(content().commits.map(\.detail) == ["9f8e7d6 · 30m", "a1b2c3d · 2h · +30 −5"])
    }

    @Test func theHeaderSummaryCountsTheFilesAgainstTheBase() {
        #expect(content().header.summary == "3 files against main")
        #expect(content(base: nil, uncommitted: [work]).header.summary == "1 file uncommitted")
        #expect(content().header.counts.text == "+42 −5")
    }

    @Test func voiceOverHearsTheStatusAsAWordWithTheFolderAndCounts() {
        let rows = content().uncommitted.files
        #expect(rows.map(\.accessibilityLabel) == [
            "DiffView.swift, Untracked, in Sources/KelpieEditor, 12 added",
            "Section.swift, Modified, in Sources/KelpieUI, 30 added, 5 removed",
        ])
    }
}
