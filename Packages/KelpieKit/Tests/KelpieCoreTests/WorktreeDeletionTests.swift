@testable import KelpieCore
import Testing

struct WorktreeDeletionTests {
    private let path = "/w/app/feature"
    private let merged = DeletedBranch(name: "feat-a", isMerged: true)
    private let open = DeletedBranch(name: "feat-b", isMerged: false)

    private func deletion(_ branches: [DeletedBranch]? = nil, isDirty: Bool = false) -> WorktreeDeletion {
        WorktreeDeletion(path: path, isListed: true, mainBranch: "main", branches: branches ?? [merged, open], isDirty: isDirty)
    }

    @Test func theBranchesOfAWorktreeAreTheOnesItCheckedOut() {
        let reflog = """
        checkout: moving from feat-b to main
        commit: b1
        checkout: moving from feat-a to feat-b
        commit: a1
        checkout: moving from 1f9e71429c210047e74eb8a7ef020490d2c90bf9 to feat-a
        """

        let used = WorktreeBranches.used(reflog: reflog, current: nil, existing: ["main", "feat-a", "feat-b"], elsewhere: ["main"], main: "main")

        #expect(used == ["feat-a", "feat-b"])
    }

    @Test func theCurrentBranchCountsEvenWhenTheReflogForgotIt() {
        #expect(WorktreeBranches.used(reflog: "", current: "feat-c", existing: ["feat-c"], elsewhere: [], main: "main") == ["feat-c"])
    }

    @Test func branchesHeldByAnotherWorktreeOrAlreadyGoneStay() {
        let reflog = "checkout: moving from feat-a to shared\ncheckout: moving from gone to feat-a"

        let used = WorktreeBranches.used(reflog: reflog, current: "shared", existing: ["main", "feat-a", "shared"], elsewhere: ["main", "shared"], main: "main")

        #expect(used == ["feat-a"])
    }

    @Test func theMainBranchNeverBelongsToAWorktree() {
        let used = WorktreeBranches.used(
            reflog: "checkout: moving from feat-a to main",
            current: "main",
            existing: ["main", "feat-a"],
            elsewhere: [],
            main: "main",
        )

        #expect(used == ["feat-a"])
    }

    @Test func noNamesMeansEveryBranchAndAnEmptyListMeansNone() throws {
        #expect(try deletion().branches(named: nil) == [merged, open])
        #expect(try deletion().branches(named: []).isEmpty)
        #expect(try deletion().branches(named: ["feat-b"]) == [open])
    }

    @Test func lostWorkNamesEachUnmergedBranchThenTheChangesThenTheDetachedCommits() {
        let all = WorktreeDeletion(path: path, isListed: true, mainBranch: "main", branches: [merged, open], isDirty: true, hasDetachedWork: true)

        #expect(all.lostWork(deleting: all.branches) == [
            "the branch feat-b, which is not merged into main",
            "uncommitted changes",
            "commits on a detached HEAD that main lacks",
        ])
        #expect(deletion([merged]).lostWork(deleting: [merged]).isEmpty)
    }

    @Test func aNameTheWorktreeDidNotUseIsRefused() {
        #expect(throws: CommandError.invalidArguments("branches names a branch this worktree did not use")) {
            try deletion().branches(named: ["feat-a", "main"])
        }
    }

    @Test func workIsLostByADirtyFolderOrADeletedBranchThatMainLacks() {
        #expect(!deletion().losesWork(deleting: [merged]))
        #expect(deletion().losesWork(deleting: [merged, open]))
        #expect(deletion(isDirty: true).losesWork(deleting: []))
    }

    @Test func aDetachedHeadWithCommitsNoBranchKeepsLosesWork() {
        let detached = WorktreeDeletion(path: path, isListed: true, mainBranch: "main", branches: [merged], isDirty: false, hasDetachedWork: true)

        #expect(detached.losesWork(deleting: []))
        #expect(detached.arguments["force"] == "true")
    }

    @Test func theConfirmedArgumentsNameTheShownBranchesAndForceOnlyALoss() throws {
        #expect(try WorktreeDeletionRequest(arguments: deletion().arguments) == WorktreeDeletionRequest(
            path: path,
            branches: ["feat-a", "feat-b"],
            force: true,
        ))
        #expect(try WorktreeDeletionRequest(arguments: deletion([merged]).arguments) == WorktreeDeletionRequest(path: path, branches: ["feat-a"], force: false))
        #expect(try WorktreeDeletionRequest(arguments: deletion([]).arguments).branches == [])
    }

    @Test func aLockIsNoLostWorkButTheConfirmationForcesItsRemoval() {
        let locked = WorktreeDeletion(path: path, isListed: true, mainBranch: "main", branches: [merged], isDirty: false, isLocked: true)

        #expect(!locked.losesWork(deleting: [merged]))
        #expect(locked.arguments["force"] == "true")
        #expect(deletion([merged]).arguments["force"] == nil)
    }

    @Test func aDeleteRequestNamesTheWorktreeByThePathGitReports() throws {
        #expect(try WorktreeDeletionRequest(arguments: ["worktree": "/tmp"]) == WorktreeDeletionRequest(path: "/private/tmp", branches: nil, force: false))
        #expect(try WorktreeDeletionRequest(arguments: ["worktree": path, "branches": "a  b", "force": "false"]).branches == ["a", "b"])
    }

    @Test(arguments: [
        ([:], "worktree is required"),
        (["worktree": "w/app/feature"], "worktree must be a worktree path from kelpie state"),
        (["worktree": "/w/app/feature", "force": "yes"], "force must be true or false"),
        (["worktree": "/w/app/feature", "project": "1"], "unknown argument project"),
    ])
    func badDeleteRequestsAreRejected(arguments: [String: String], reason: String) {
        #expect(throws: CommandError.invalidArguments(reason)) { try WorktreeDeletionRequest(arguments: arguments) }
    }
}
