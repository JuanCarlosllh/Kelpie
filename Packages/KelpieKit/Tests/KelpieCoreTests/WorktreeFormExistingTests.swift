import Foundation
import KelpieCore
import Testing

struct WorktreeFormExistingTests {
    private let project = ProjectID(rawValue: 3)

    private static func branch(_ name: String, daysAgo: Double, worktreePath: String? = nil) -> ListedBranch {
        ListedBranch(
            name: name,
            location: name.hasPrefix("origin/") ? .origin : .local,
            committed: Date(timeIntervalSince1970: 1_800_000_000 - daysAgo * 86400),
            worktreePath: worktreePath,
        )
    }

    private static let branches = [
        branch("main", daysAgo: 3, worktreePath: "/work/app"),
        branch("origin/main", daysAgo: 2),
        branch("review", daysAgo: 1),
        branch("origin/review", daysAgo: 1),
        branch("origin/colleague", daysAgo: 4),
        branch("busy", daysAgo: 5, worktreePath: "/work/workspaces/app/busy-work"),
        branch("fix-review", daysAgo: 0.5),
    ]

    private func loaded() -> WorktreeForm {
        var form = WorktreeForm(project: project, hasTracker: true, lastSegment: .branch)
        form.load(Self.branches, defaultBase: "origin/main", for: project)
        return form
    }

    private func typed(_ text: String) -> WorktreeForm {
        var form = loaded()
        form.edit(text)
        return form
    }

    // Catches: a branch on both sides listed twice, or a pick that cannot tell a tracking branch will be made
    @Test func anEmptyBranchFieldSuggestsEveryBranchNewestFirstMarkedByWhereItIs() {
        var form = loaded()
        _ = form.moveHighlight(by: 1)
        let suggestions = form.branchSuggestions

        #expect(suggestions.map(\.name) == ["fix-review", "review", "main", "origin/colleague", "busy"])
        #expect(suggestions.map(\.location) == [.local, .both, .both, .origin, .local])
    }

    @Test(arguments: ["rev", "REV"])
    func typedTextSuggestsPrefixMatchesFirst(text: String) {
        #expect(typed(text).branchSuggestions.map(\.name) == ["review", "fix-review"])
    }

    @Test func anOriginBranchMatchesAPrefixWithoutOrigin() {
        #expect(typed("coll").branchSuggestions.map(\.name) == ["origin/colleague"])
    }

    // Catches: a branch git would refuse offered as a pick, without saying where it is checked out
    @Test func aBranchCheckedOutElsewhereIsUnavailableWithItsWorktreesName() {
        var form = loaded()
        _ = form.moveHighlight(by: 1)
        let suggestions = form.branchSuggestions

        #expect(suggestions.first { $0.name == "busy" }?.worktreeFolderName == "busy-work")
        #expect(suggestions.first { $0.name == "main" }?.worktreeFolderName == "app")
        #expect(suggestions.first { $0.name == "review" }?.worktreeFolderName == nil)
    }

    @Test func anUnavailableBranchCannotBePicked() throws {
        var form = loaded()
        _ = form.moveHighlight(by: 1)
        try form.pick(#require(form.branchSuggestions.first { $0.name == "busy" }))

        #expect(form.text == "")
        #expect(!form.canCreate)
    }

    // Catches: a typed name that matches nothing creating a new branch by mistake
    @Test(arguments: [("review", true), ("origin/colleague", true), ("revie", false), ("colleague", false), ("busy", false), ("main", false), ("", false)])
    func createIsEnabledOnlyForAListedAvailableBranch(text: String, enabled: Bool) {
        #expect(typed(text).canCreate == enabled)
    }

    // Catches: origin/NAME refused because its local namesake is listed under NAME, though the command opens it
    @Test(arguments: [("origin/review", true), ("origin/fix-review", true), ("origin/main", false), ("origin/busy", false)])
    func originAndALocalNameNamesTheListedLocalBranch(text: String, enabled: Bool) {
        let form = typed(text)

        #expect(form.canCreate == enabled)
        #expect(form.existingBranch.map { _ in form.arguments } == (enabled ? ["project": "3", "existing": text] : nil))
    }

    @Test func startFromAndBranchNameAreDisabledOnlyInBranch() {
        var form = loaded()
        #expect(!form.isStartFromEnabled)
        #expect(!form.isBranchNameEnabled)

        form.select(.name)
        #expect(form.isStartFromEnabled)
        #expect(form.isBranchNameEnabled)
    }

    // Catches: a base or branch override typed in another segment sent with existing, which the command refuses
    @Test(arguments: [("review", "review"), ("origin/colleague", "origin/colleague")])
    func theSheetSendsOnlyTheExistingBranch(text: String, existing: String) {
        var form = loaded()
        form.editBase("origin/colleague")
        form.editBranchName("jc/other")
        form.edit(text)

        #expect(form.arguments == ["project": "3", "existing": existing])
    }

    // Catches: Return creating with the highlighted row ignored, or the list staying open over the picked branch
    @Test func theArrowsAndReturnPickTheHighlightedBranch() {
        var form = typed("rev")
        #expect(form.highlightedBranch == 0)
        let moved = form.moveHighlight(by: 1)
        #expect(moved)
        #expect(form.highlightedBranch == 1)

        let picked = form.pickHighlighted()
        #expect(picked)
        #expect(form.text == "fix-review")
        #expect(form.branchSuggestions.isEmpty)
        #expect(form.canCreate)
        let pickedAgain = form.pickHighlighted()
        #expect(!pickedAgain)
    }

    @Test func escapeClosesTheBranchListBeforeTheSheet() {
        var form = loaded()
        _ = form.moveHighlight(by: 1)

        let dismissed = form.dismissSuggestions()
        #expect(dismissed)
        #expect(form.branchSuggestions.isEmpty)
        let dismissedAgain = form.dismissSuggestions()
        #expect(!dismissedAgain)

        form.edit("r")
        #expect(!form.branchSuggestions.isEmpty)
    }

    @Test func otherSegmentsShowNoBranchList() {
        var form = loaded()
        form.select(.name)

        let moved = form.moveHighlight(by: 1)
        #expect(form.branchSuggestions.isEmpty)
        #expect(!moved)
    }
}
