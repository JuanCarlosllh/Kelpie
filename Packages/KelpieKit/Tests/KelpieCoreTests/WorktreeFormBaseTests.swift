import Foundation
import KelpieCore
import Testing

struct WorktreeFormBaseTests {
    private let project = ProjectID(rawValue: 3)
    private let other = ProjectID(rawValue: 4)

    private static func branch(_ name: String, daysAgo: Double) -> ListedBranch {
        ListedBranch(
            name: name,
            location: name.hasPrefix("origin/") ? .origin : .local,
            committed: Date(timeIntervalSince1970: 1_800_000_000 - daysAgo * 86400),
        )
    }

    private static let branches = [
        branch("main", daysAgo: 3),
        branch("origin/release-2", daysAgo: 9),
        branch("fix-release", daysAgo: 1),
        branch("release-1", daysAgo: 5),
        branch("origin/main", daysAgo: 2),
    ]

    private func loaded() -> WorktreeForm {
        var form = WorktreeForm(project: project, hasTracker: false)
        form.load(Self.branches, defaultBase: "origin/main", for: project)
        form.edit("fix-login")
        return form
    }

    // Catches: the default base sent as an argument, so a socket replay pins a branch the user never chose
    @Test func startFromShowsTheDefaultBaseAndSendsNoBase() {
        let form = loaded()

        #expect(form.base == "origin/main")
        #expect(form.arguments == ["project": "3", "name": "fix-login"])
    }

    @Test func aChosenBaseIsSent() {
        var form = loaded()
        form.editBase(" origin/release-2 ")

        #expect(form.arguments == ["project": "3", "name": "fix-login", "base": "origin/release-2"])
    }

    // Catches: an emptied Start from sent as an empty base, which the command refuses
    @Test func anEmptiedBaseFallsBackToTheDefault() {
        var form = loaded()
        form.editBase("  ")

        #expect(form.arguments == ["project": "3", "name": "fix-login"])
    }

    @Test(arguments: ["", "origin/main"])
    func anEmptyOrPickedBaseSuggestsEveryBranchNewestFirst(base: String) {
        var form = loaded()
        form.editBase(base)

        #expect(form.baseSuggestions == ["fix-release", "origin/main", "main", "release-1", "origin/release-2"])
    }

    // Catches: an origin branch ranked as a mere substring match because of its origin/ prefix
    @Test(arguments: ["rel", "REL"])
    func typedTextSuggestsPrefixMatchesFirstThenOtherMatchesEachNewestFirst(typed: String) {
        var form = loaded()
        form.editBase(typed)

        #expect(form.baseSuggestions == ["release-1", "origin/release-2", "fix-release"])
    }

    // Catches: the old project's branches suggested, or its base sent to git in the new project
    @Test func changingTheProjectReloadsSuggestionsAndResetsTheBase() {
        var form = loaded()
        form.editBase("release-1")

        form.project = other
        #expect(form.base == "")
        #expect(form.baseSuggestions.isEmpty)

        form.load(Self.branches, defaultBase: "origin/main", for: project)
        #expect(form.baseSuggestions.isEmpty)

        form.load([Self.branch("origin/trunk", daysAgo: 1)], defaultBase: "origin/trunk", for: other)
        #expect(form.base == "origin/trunk")
        #expect(form.baseSuggestions == ["origin/trunk"])
        #expect(form.arguments == ["project": "4", "name": "fix-login"])
    }

    // Catches: a base typed before the branches arrive replaced by the default
    @Test func aBaseTypedBeforeTheBranchesArriveIsKept() {
        var form = WorktreeForm(project: project, hasTracker: false)
        form.editBase("release-1")
        form.load(Self.branches, defaultBase: "origin/main", for: project)

        #expect(form.base == "release-1")
    }

    @Test func aCreationWithANoteKeepsTheSheetOpenWithTheNote() {
        var form = loaded()
        form.startCreating()
        form.finish(note: "origin/main could not be fetched, so the worktree starts at its last fetched commit")

        #expect(!form.isCreating)
        #expect(form.createdNote == "origin/main could not be fetched, so the worktree starts at its last fetched commit")
        #expect(!form.canCreate)
    }
}
