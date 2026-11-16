import Foundation
import KelpieCore
import Testing

/// The lists open as a combo box's does: on typing or the Down arrow, and close on Escape, a pick or leaving the field.
struct WorktreeFormSuggestionListTests {
    private let project = ProjectID(rawValue: 3)

    private let branches = [
        ListedBranch(name: "main", location: .both, committed: Date(timeIntervalSince1970: 1_800_000_000)),
        ListedBranch(name: "review", location: .local, committed: Date(timeIntervalSince1970: 1_800_100_000)),
    ]

    private func loaded() -> WorktreeForm {
        var form = WorktreeForm(project: project, hasTracker: true, lastSegment: .branch)
        form.load(branches, defaultBase: "origin/main", for: project)
        return form
    }

    // Catches: a list that covers the sheet as soon as Branch is chosen
    @Test func choosingBranchLeavesItsListClosed() {
        var form = WorktreeForm(project: project, hasTracker: true)
        form.load(branches, defaultBase: "origin/main", for: project)

        form.select(.branch)

        #expect(form.branchSuggestions.isEmpty)
    }

    @Test func theDownArrowOpensEveryBranchNewestFirst() {
        var form = loaded()

        let opened = form.moveHighlight(by: 1)

        #expect(opened)
        #expect(form.branchSuggestions.map(\.name) == ["review", "main"])
        #expect(form.highlightedBranch == 0)
    }

    @Test func theUpArrowLeavesAClosedListClosed() {
        var form = loaded()

        let moved = form.moveHighlight(by: -1)

        #expect(!moved)
        #expect(form.branchSuggestions.isEmpty)
    }

    @Test func typingOpensTheList() {
        var form = loaded()

        form.edit("ma")

        #expect(form.branchSuggestions.map(\.name) == ["main"])
    }

    // Catches: a list that only a pick could close
    @Test func leavingTheFieldClosesBothLists() {
        var form = loaded()
        form.edit("re")
        form.closeSuggestions()
        #expect(form.branchSuggestions.isEmpty)

        form.select(.smart)
        form.edit("login")
        form.showSearch(.success([]), for: "login")
        form.closeSuggestions()
        #expect(form.suggestions.isEmpty)
    }

    @Test func aClosedListLetsEscapeCancelTheSheet() {
        var form = loaded()

        let closed = form.dismissSuggestions()

        #expect(!closed)
    }
}
