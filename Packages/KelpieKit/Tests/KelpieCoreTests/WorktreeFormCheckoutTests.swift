import KelpieCore
import Testing

struct WorktreeFormCheckoutTests {
    private let project = ProjectID(rawValue: 3)

    private func named() -> WorktreeForm {
        var form = WorktreeForm(project: project, hasTracker: false)
        form.edit("fix-login")
        return form
    }

    @Test func checkoutDefaultsToFullAndSendsNoSparse() {
        let form = named()

        #expect(form.checkout == .full)
        #expect(form.canCreate)
        #expect(form.arguments == ["project": "3", "name": "fix-login"])
    }

    // Catches: an empty sparse list sent, which git would turn into a worktree with only the root files
    @Test func createIsDisabledWhileOnlySelectedFoldersHasNoFolder() {
        var form = named()
        form.selectCheckout(.selectedFolders)
        #expect(!form.canCreate)

        form.editFolders(["src/app"])
        #expect(form.canCreate)

        form.editFolders([])
        #expect(!form.canCreate)
    }

    @Test func theFoldersAreSentOnePerLine() {
        var form = named()
        form.selectCheckout(.selectedFolders)
        form.editFolders(["src/my app", "docs"])

        #expect(form.arguments == ["project": "3", "name": "fix-login", "sparse": "src/my app\ndocs"])
    }

    // Catches: folders picked and then abandoned for Full Checkout still reaching git
    @Test func fullCheckoutKeepsTheFoldersButSendsNone() {
        var form = named()
        form.selectCheckout(.selectedFolders)
        form.editFolders(["docs"])

        form.selectCheckout(.full)

        #expect(form.folders == ["docs"])
        #expect(form.arguments == ["project": "3", "name": "fix-login"])
    }

    @Test func tokensDropSlashesBlanksAndRepeats() {
        var form = named()
        form.editFolders([" /src/my app/ ", "", "docs", "src/my app", " / "])

        #expect(form.folders == ["src/my app", "docs"])
    }
}
