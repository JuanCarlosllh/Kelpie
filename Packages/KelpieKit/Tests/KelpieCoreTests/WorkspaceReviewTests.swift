import Foundation
@testable import KelpieCore
import Testing

/// Diffs open beside the agent's terminal and leave it the keys, and one preview tab walks through the files.
struct WorkspaceReviewTests {
    private func terminalSpace() -> (Workspace, TabID) {
        var workspace = Workspace()
        let terminal = workspace.newTerminal().id
        workspace.attach(terminal, to: .scratchpad)
        return (workspace, terminal)
    }

    @Test func theFirstDiffSplitsRightAndTheTerminalKeepsTheKeys() throws {
        var (workspace, terminal) = terminalSpace()
        let terminalPane = workspace.layout(of: .scratchpad).pane(of: terminal)?.id
        let diff = workspace.newDocument(.diff, at: "diff:/w?file=a", isPreview: true)

        try workspace.openForReview(diff, in: .scratchpad)

        let layout = workspace.layout(of: .scratchpad)
        #expect(layout.panes.count == 2)
        #expect(layout.focused == terminalPane)
        #expect(layout.focusedTerminal == terminal)
        #expect(layout.pane(of: diff)?.id != terminalPane)
        #expect(layout.pane(of: diff)?.selected == diff)
    }

    @Test func laterDiffsOpenInTheReviewPane() throws {
        var (workspace, _) = terminalSpace()
        let first = workspace.newDocument(.diff, at: "diff:/w?file=a")
        let second = workspace.newDocument(.diff, at: "diff:/w?file=b")

        try workspace.openForReview(first, in: .scratchpad)
        try workspace.openForReview(second, in: .scratchpad)

        let layout = workspace.layout(of: .scratchpad)
        #expect(layout.panes.count == 2)
        #expect(layout.pane(of: first)?.id == layout.pane(of: second)?.id)
        #expect(layout.pane(of: second)?.selected == second)
    }

    @Test func aSpaceWithoutTabsGetsTheDiffAsItsOnlyPane() throws {
        var workspace = Workspace()
        let diff = workspace.newDocument(.diff, at: "diff:/w?file=a")

        try workspace.openForReview(diff, in: .scratchpad)

        #expect(workspace.layout(of: .scratchpad).terminals == [diff])
    }

    @Test func thePreviewIsRetargetedAndAKeptTabIsNot() throws {
        var (workspace, _) = terminalSpace()
        let diff = workspace.newDocument(.diff, at: "diff:/w?file=a", isPreview: true)
        try workspace.openForReview(diff, in: .scratchpad)
        #expect(workspace.preview(of: .diff, in: .scratchpad) == diff)

        workspace.retarget(diff, to: "diff:/w?file=b")
        #expect(workspace.tab(.diff, at: "diff:/w?file=b") == diff)
        #expect(workspace.tab(.diff, at: "diff:/w?file=a") == nil)

        workspace.keep(diff)
        #expect(workspace.preview(of: .diff, in: .scratchpad) == nil)
        #expect(workspace.document(diff)?.isPreview == nil)
    }

    @Test func revealingAnOpenTabSelectsItWithoutMovingTheKeys() throws {
        var (workspace, terminal) = terminalSpace()
        let first = workspace.newDocument(.diff, at: "diff:/w?file=a")
        let second = workspace.newDocument(.diff, at: "diff:/w?file=b")
        try workspace.openForReview(first, in: .scratchpad)
        try workspace.openForReview(second, in: .scratchpad)

        try workspace.reveal(first)

        let layout = workspace.layout(of: .scratchpad)
        #expect(layout.pane(of: first)?.selected == first)
        #expect(layout.focusedTerminal == terminal)
    }

    /// The Review Branch button closes the review only while the user sees it, and otherwise brings it up.
    @Test func theBranchReviewCountsAsShownOnlyWhileItsPaneSelectsIt() throws {
        var workspace = Workspace()
        let space = Space.worktree("/w")
        let branch = workspace.newDocument(.diff, at: DiffTarget(root: "/w", scope: .branch).location)
        let uncommitted = workspace.newDocument(.diff, at: DiffTarget(root: "/w", scope: .uncommitted).location)
        #expect(workspace.shownReview(.branch, in: space) == nil)

        try workspace.openForReview(branch, in: space)
        #expect(workspace.shownReview(.branch, in: space) == branch)

        try workspace.openForReview(uncommitted, in: space)
        #expect(workspace.shownReview(.branch, in: space) == nil)
        #expect(workspace.shownReview(.uncommitted, in: space) == uncommitted)

        try workspace.reveal(branch)
        #expect(workspace.shownReview(.branch, in: space) == branch)
        #expect(workspace.shownReview(.branch, in: .scratchpad) == nil)
    }

    @Test func aPreviewSurvivesTheLayoutFileAndAnOldEntryStillLoads() throws {
        let preview = SavedDocument(id: TabID(rawValue: 4), kind: .diff, location: "diff:/w?file=a", isPreview: true)
        let data = try JSONEncoder().encode(preview)
        #expect(try JSONDecoder().decode(SavedDocument.self, from: data) == preview)

        let old = #"{"id":4,"kind":"file","location":"/w/a.swift"}"#
        #expect(try JSONDecoder().decode(SavedDocument.self, from: Data(old.utf8)).isPreview == nil)
    }

    /// Layouts saved before reviews named one file per diff tab, so each restores as its scope's review at that file.
    @Test func anOldDiffTabBecomesItsScopesReviewAndRemembersItsFile() throws {
        var workspace = Workspace()
        let old = workspace.newDocument(.diff, at: "diff:/w?file=a.txt&scope=branch", isPreview: true)
        let review = workspace.newDocument(.diff, at: "diff:/w?scope=uncommitted")
        try workspace.openForReview(old, in: .scratchpad)
        try workspace.openForReview(review, in: .scratchpad)

        let files = workspace.migrateReviews()

        #expect(workspace.document(old)?.location == "diff:/w?scope=branch")
        #expect(workspace.document(review)?.location == "diff:/w?scope=uncommitted")
        #expect(files == [old: "a.txt"])
    }

    @Test func copiesOfOneReviewCollapseIntoTheFirstWhichStaysKeptIfAnyWas() throws {
        var workspace = Workspace()
        let first = workspace.newDocument(.diff, at: "diff:/w?file=a.txt&scope=branch", isPreview: true)
        let copy = workspace.newDocument(.diff, at: "diff:/w?file=b.txt&scope=branch")
        try workspace.openForReview(first, in: .scratchpad)
        try workspace.openForReview(copy, in: .scratchpad)

        _ = workspace.migrateReviews()

        #expect(workspace.layout(of: .scratchpad).terminals == [first])
        #expect(workspace.document(copy) == nil)
        #expect(workspace.document(first)?.isPreview == nil)
    }
}
