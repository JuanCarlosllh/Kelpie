import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

struct SourceControlPanelTests {
    private let feature = Space.worktree("/w/app/feature")
    private let changes = SpaceChanges(head: "abc1234", branch: "feature", base: nil, uncommitted: [], commits: [], commitCount: 0, branchFiles: [])

    @Test func theScratchpadHasNoRepository() {
        #expect(SourceControlPanel.resolve(.scratchpad, refresh: SourceControlRefresh()) == .absent(.scratchpad))
    }

    @Test func aSpaceNotReadYetIsLooking() {
        #expect(SourceControlPanel.resolve(feature, refresh: SourceControlRefresh()) == .absent(.looking))
    }

    @Test(arguments: [(ChangeError.notRepository, SourceControlAbsence.notRepository), (.noCommits, .noCommits), (.failed, .unavailable(.failed))])
    func aSpaceWithoutListsSaysWhy(error: ChangeError, absence: SourceControlAbsence) {
        var refresh = SourceControlRefresh()
        _ = refresh.fail(error, of: feature)
        #expect(SourceControlPanel.resolve(feature, refresh: refresh) == .absent(absence))
    }

    @Test func aFailedRefreshKeepsShowingTheLastListsWithTheProblem() {
        var refresh = SourceControlRefresh()
        refresh.apply(changes, to: feature)
        _ = refresh.fail(.timedOut, of: feature)
        #expect(SourceControlPanel.resolve(feature, refresh: refresh) == .shown(changes, problem: .timedOut))
    }

    @Test func theSnapshotNamesTheBaseAndCountsTheCommitsLeftOut() {
        let commit = BranchCommit(hash: "abc1234", author: "Kelpie", date: Date(timeIntervalSince1970: 0), parents: ["0"], subject: "s", files: [])
        let long = SpaceChanges(
            head: "abc1234",
            branch: "feature",
            base: ChangeBase(name: "origin/main", mergeBase: "0"),
            uncommitted: [],
            commits: [commit],
            commitCount: 210,
            branchFiles: [],
        )
        let snapshot = SourceControlPanel.shown(long, problem: nil).snapshot(of: feature)
        #expect(snapshot.base == "origin/main")
        #expect(snapshot.moreCommits == 209)
        #expect(snapshot.absence == nil)
    }
}
