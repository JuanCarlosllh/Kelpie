import KelpieCore
@testable import KelpieUI
import Testing

struct WorktreeDeletionTextTests {
    private let merged = DeletedBranch(name: "feat-a", isMerged: true)
    private let open = DeletedBranch(name: "feat-b", isMerged: false)

    private func text(
        _ branches: [DeletedBranch],
        isDirty: Bool = false,
        isListed: Bool = true,
        hasDetachedWork: Bool = false,
        isLocked: Bool = false,
        terminals: Int = 0,
        running: [CloseRisk] = [],
    ) -> WorktreeDeletionText {
        WorktreeDeletionText(
            WorktreeDeletion(
                path: "/w/app/acme-1-try-it",
                isListed: isListed,
                mainBranch: "master",
                branches: branches,
                isDirty: isDirty,
                hasDetachedWork: hasDetachedWork,
                isLocked: isLocked,
            ),
            terminals: terminals,
            running: running,
        )
    }

    @Test func theQuestionNamesTheWorktreeFolder() {
        #expect(text([]).message == "Delete the worktree “acme-1-try-it”?")
    }

    @Test func theCountOfDeletedBranchesIsAlwaysStated() {
        #expect(text([]).details == ["Kelpie deletes its folder. No branches are deleted."])
        #expect(text([merged]).details == ["Kelpie deletes its folder and 1 branch: feat-a."])
        #expect(text([merged, DeletedBranch(name: "feat-c", isMerged: true)]).details == ["Kelpie deletes its folder and 2 branches: feat-a, feat-c."])
    }

    @Test func everyUnmergedBranchIsNamedAgainstTheMainBranch() {
        #expect(text([merged, open]).details.last == "feat-b is not merged into master. Its commits will be lost.")
        let both = text([DeletedBranch(name: "feat-a", isMerged: false), open])
        #expect(both.details.last == "feat-a, feat-b are not merged into master. Their commits will be lost.")
    }

    @Test func uncommittedChangesAndOpenTerminalsAreAnnounced() {
        #expect(text([], isDirty: true, terminals: 1).details == [
            "Kelpie deletes its folder. No branches are deleted.",
            "The folder has uncommitted changes. They will be lost.",
            "Its terminal will close.",
        ])
        #expect(text([], terminals: 2).details.last == "Its 2 terminals will close.")
    }

    @Test func programsThatRunInItsTerminalsAreNamedOnce() {
        let claude = AgentKind(rawValue: "claude")

        #expect(text([], terminals: 3, running: [.program("npm"), .agent(claude, .idle), .program("npm")]).details.last
            == "npm and Claude run in its terminals. They will stop.")
        #expect(text([], terminals: 1, running: [.program("npm")]).details.last == "npm runs in its terminal. It will stop.")
    }

    @Test func aWorktreeGitNoLongerListsOnlyClosesItsTerminals() {
        #expect(text([], isListed: false, terminals: 1).details == [
            "Git no longer lists this worktree, so Kelpie only closes its terminals.",
            "Its terminal will close.",
        ])
    }

    @Test func commitsOnlyTheDetachedHeadHoldsAreAnnounced() {
        #expect(text([merged], hasDetachedWork: true).details == [
            "Kelpie deletes its folder and 1 branch: feat-a.",
            "Its detached HEAD holds commits that are not in master. They will be lost.",
        ])
    }

    @Test func aLockedWorktreeWarnsThatKelpieUnlocksItAndReturnCancels() {
        let locked = text([merged], isLocked: true, terminals: 1)

        #expect(locked.details == [
            "Kelpie deletes its folder and 1 branch: feat-a.",
            "Git has locked this worktree. Kelpie unlocks it before it deletes it.",
            "Its terminal will close.",
        ])
        #expect(locked.defaultsToCancel)
    }

    @Test func returnCancelsExactlyWhenWorkWouldBeLost() {
        #expect(!text([merged]).defaultsToCancel)
        #expect(text([merged, open]).defaultsToCancel)
        #expect(text([], isDirty: true).defaultsToCancel)
        #expect(text([], hasDetachedWork: true).defaultsToCancel)
    }

    // Catches: a warning in a multiple deletion that does not say which worktree loses work
    @Test func aMultipleDeletionNamesEachWorktreeAboveItsDetails() {
        let many = WorktreeDeletionText(many: [text([merged]), text([open])])

        #expect(many.message == "Delete 2 worktrees?")
        #expect(many.details == [
            "acme-1-try-it\nKelpie deletes its folder and 1 branch: feat-a.",
            "acme-1-try-it\nKelpie deletes its folder and 1 branch: feat-b.\nfeat-b is not merged into master. Its commits will be lost.",
        ])
    }

    // Catches: Return deleting several worktrees when only one of them loses work
    @Test func oneWorktreeThatLosesWorkMakesReturnCancelTheMultipleDeletion() {
        #expect(!WorktreeDeletionText(many: [text([merged]), text([])]).defaultsToCancel)
        #expect(WorktreeDeletionText(many: [text([merged]), text([], isDirty: true)]).defaultsToCancel)
    }
}
