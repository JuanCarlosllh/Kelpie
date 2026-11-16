import Foundation
import KelpieCore
import Testing

struct WorktreeFormFoldersTests {
    private let project = ProjectID(rawValue: 3)

    private static let branches = ["main", "origin/main", "release-1", "origin/topic"].map {
        ListedBranch(name: $0, location: $0.hasPrefix("origin/") ? .origin : .local, committed: Date(timeIntervalSince1970: 1_800_000_000))
    }

    private func sparse(in segment: WorktreeForm.Segment = .name) -> WorktreeForm {
        var form = WorktreeForm(project: project, hasTracker: true, lastSegment: segment)
        form.load(Self.branches, defaultBase: "origin/main", for: project)
        form.selectCheckout(.selectedFolders)
        return form
    }

    @Test func fullCheckoutReadsNoFolders() {
        var form = sparse()
        form.selectCheckout(.full)

        #expect(form.folderListing == nil)
    }

    @Test func foldersAreReadFromStartFromOrTheDefaultWhenItIsBlank() {
        var form = sparse()
        #expect(form.folderListing == WorktreeForm.FolderListing(base: "origin/main", parent: ""))

        form.editBase("release-1")
        #expect(form.folderListing == WorktreeForm.FolderListing(base: "release-1", parent: ""))

        form.editBase("  ")
        #expect(form.folderListing == WorktreeForm.FolderListing(base: "origin/main", parent: ""))
    }

    // Catches: suggestions read from Start from, which Branch disables, instead of the branch to open
    @Test func inBranchFoldersAreReadFromThePickedBranch() {
        var form = sparse(in: .branch)
        #expect(form.folderListing == nil)

        form.edit("origin/topic")

        #expect(form.folderListing == WorktreeForm.FolderListing(base: "origin/topic", parent: ""))
    }

    @Test func aBranchToOpenSendsItsFolders() {
        var form = sparse(in: .branch)
        form.edit("origin/topic")
        #expect(!form.canCreate)

        form.editFolders(["docs"])

        #expect(form.canCreate)
        #expect(form.arguments == ["project": "3", "existing": "origin/topic", "sparse": "docs"])
    }

    @Test(arguments: [
        ("", ""),
        ("sr", ""),
        ("src/", "src"),
        ("/src/my", "src"),
        ("src/my app/x", "src/my app"),
    ])
    func theTypedPathPicksTheFolderToList(typed: String, parent: String) {
        var form = sparse()
        form.typeFolder(typed)

        #expect(form.folderListing?.parent == parent)
    }

    @Test func aListedFolderIsNotReadAgain() {
        var form = sparse()
        form.load(folders: ["docs", "src"], for: WorktreeForm.FolderListing(base: "origin/main", parent: ""))

        #expect(form.folderListing == nil)

        form.typeFolder("src/")
        #expect(form.folderListing == WorktreeForm.FolderListing(base: "origin/main", parent: "src"))
    }

    @Test func suggestionsFollowTheTypedPathWithPrefixMatchesFirstAndNoChosenFolder() {
        var form = sparse()
        form.load(folders: ["src/app", "src/lib", "src/my app", "src/shared-lib"], for: WorktreeForm.FolderListing(base: "origin/main", parent: "src"))
        form.editFolders(["src/app"])

        #expect(form.folderSuggestions(for: "src/") == ["src/lib", "src/my app", "src/shared-lib"])
        #expect(form.folderSuggestions(for: "src/LI") == ["src/lib", "src/shared-lib"])
        #expect(form.folderSuggestions(for: "docs/") == [])
    }

    // Catches: the folders of another project's origin/main offered, because both projects name their base alike
    @Test func anotherProjectReadsItsOwnFoldersAndKeepsTheChosenOnes() {
        var form = sparse()
        form.load(folders: ["docs"], for: WorktreeForm.FolderListing(base: "origin/main", parent: ""))
        form.editFolders(["docs"])

        form.project = ProjectID(rawValue: 4)
        form.load(Self.branches, defaultBase: "origin/main", for: ProjectID(rawValue: 4))

        #expect(form.folderListing == WorktreeForm.FolderListing(base: "origin/main", parent: ""))
        #expect(form.folders == ["docs"])
    }

    // Catches: folders of the previous Start from offered after the user picked another branch
    @Test func foldersOfAnotherBaseAreDropped() {
        var form = sparse()
        form.load(folders: ["docs"], for: WorktreeForm.FolderListing(base: "origin/main", parent: ""))
        form.editBase("release-1")
        form.load(folders: ["old"], for: WorktreeForm.FolderListing(base: "origin/main", parent: ""))

        #expect(form.folderSuggestions(for: "") == [])
        #expect(form.folderListing == WorktreeForm.FolderListing(base: "release-1", parent: ""))
    }
}
