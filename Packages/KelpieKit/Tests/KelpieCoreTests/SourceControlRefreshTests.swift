import Foundation
import KelpieCore
import Testing

private func changes(_ head: String, files: Int = 1) -> SpaceChanges {
    let list = (0 ..< files).map { FileChange(path: "f\($0).txt", previousPath: nil, status: .modified, additions: 1, deletions: 0) }
    return SpaceChanges(head: head, branch: "feature", base: nil, uncommitted: list, commits: [], commitCount: 0, branchFiles: list)
}

struct SourceControlRefreshTests {
    private let space = Space.worktree("/w/app/feature")

    @Test func aFailedRefreshKeepsTheLastListsAndSaysWhy() {
        var refresh = SourceControlRefresh()
        refresh.apply(changes("a"), to: space)
        _ = refresh.fail(.timedOut, of: space)
        #expect(refresh.changes[space]?.head == "a")
        #expect(refresh.errors[space] == .timedOut)
    }

    @Test func theSameErrorIsReportedOnceSoTheLogNamesItOnce() {
        var refresh = SourceControlRefresh()
        let first = refresh.fail(.failed, of: space)
        let again = refresh.fail(.failed, of: space)
        let other = refresh.fail(.timedOut, of: space)
        #expect(first)
        #expect(!again)
        #expect(other)
    }

    @Test func aGoodReadClearsTheError() {
        var refresh = SourceControlRefresh()
        _ = refresh.fail(.failed, of: space)
        refresh.apply(changes("b"), to: space)
        #expect(refresh.errors[space] == nil)
        let afterRecovery = refresh.fail(.failed, of: space)
        #expect(afterRecovery)
    }

    /// A folder that stopped being a repository has no branch left to list, so its old lists would mislead.
    @Test(arguments: [ChangeError.notRepository, .noCommits])
    func aFolderWithoutHistoryDropsItsLists(error: ChangeError) {
        var refresh = SourceControlRefresh()
        refresh.apply(changes("a"), to: space)
        _ = refresh.fail(error, of: space)
        #expect(refresh.changes[space] == nil)
    }

    @Test func aLongListShowsItsFirstFiveHundredAndCountsTheRest() {
        let list = ChangeList(changes("a", files: 503).uncommitted)
        #expect(list.files.count == ChangeList.limit)
        #expect(list.more == 3)
        #expect(ChangeList(changes("a", files: 2).uncommitted).more == 0)
    }
}
