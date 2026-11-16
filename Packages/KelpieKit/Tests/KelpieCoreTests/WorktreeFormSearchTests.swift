import KelpieCore
import Testing

struct WorktreeFormSearchTests {
    private static let login = suggestion("ACME-12", "Fix login", branch: "ACME-12/fix-login")
    private static let keys = suggestion("ACME-14", "Rotate login keys", branch: "ACME-14/rotate-login-keys")
    private static let setup = IssueError("Add the site, email and API token in Settings > Jira to search issues.", settings: "jira")

    private static func suggestion(_ key: String, _ title: String, branch: String) -> IssueSuggestion {
        IssueSuggestion(
            issue: IssueSummary(key: key, title: title, status: IssueStatus(name: "To Do", category: .toDo), typeName: "Bug", typeIcon: nil, url: nil),
            branch: branch,
        )
    }

    private func typed(_ text: String, in segment: WorktreeForm.Segment = .smart) -> WorktreeForm {
        var form = WorktreeForm(project: ProjectID(rawValue: 3), hasTracker: true, lastSegment: segment)
        for count in 1 ... text.count {
            form.edit(String(text.prefix(count)))
        }
        return form
    }

    private func found(_ suggestions: [IssueSuggestion], for text: String = "login") -> WorktreeForm {
        var form = typed(text)
        form.showSearch(.success(suggestions), for: text)
        return form
    }

    @Test(arguments: [("login", "login"), (" fix login ", "fix login"), ("ACME-12", "ACME-12")])
    func wordsOrAKeyTypedInSmartAreSearched(text: String, query: String) {
        let form = typed(text)

        #expect(form.searchQuery == query)
        #expect(form.isSearching)
    }

    // Catches: a search for a name, a single letter, a link waiting for its lookup, or empty text
    @Test func nameOneLetterAndLinksAreNotSearched() {
        #expect(typed("login", in: .name).searchQuery == nil)
        #expect(typed("l").searchQuery == nil)
        var link = typed("x")
        link.edit("https://acme.atlassian.net/browse/ACME-12")
        #expect(link.searchQuery == nil)
        #expect(!link.isSearching)
    }

    @Test func aReplyListsTheSuggestionsWithTheFirstHighlighted() {
        let form = found([Self.login, Self.keys])

        #expect(!form.isSearching)
        #expect(form.suggestions == [Self.login, Self.keys])
        #expect(form.highlighted == 0)
    }

    // Catches: a slow reply for older text replacing the list of the text now in the field
    @Test func aReplyForOlderTextIsDropped() {
        var form = typed("login")
        form.showSearch(.success([Self.login]), for: "logi")

        #expect(form.suggestions.isEmpty)
        #expect(form.isSearching)
    }

    @Test func arrowsMoveTheHighlightWithinTheList() {
        var form = found([Self.login, Self.keys])

        let moves = [1, 1, -1].map { form.moveHighlight(by: $0) ? form.highlighted : -1 }

        #expect(moves == [1, 1, 0])
    }

    // Catches: Up and Down swallowed when no list shows, so the caret never moves
    @Test func arrowsAreLeftToTheFieldWithoutAList() {
        var form = typed("login")

        let moved = form.moveHighlight(by: 1)

        #expect(!moved)
    }

    // Catches: a pick that sends the raw search text, searches the branch again, or keeps the list open
    @Test func pickingAnIssueNamesTheWorktreeAndBranchAfterIt() {
        var form = found([Self.login, Self.keys])
        _ = form.moveHighlight(by: 1)

        let picked = form.pickHighlighted()

        #expect(picked)

        #expect(form.text == "ACME-14/rotate-login-keys")
        #expect(form.note == "Rotate login keys")
        #expect(form.suggestions.isEmpty)
        #expect(form.searchQuery == nil)
        #expect(form.canCreate)
        #expect(form.arguments == ["project": "3", "name": "ACME-14/rotate-login-keys"])
    }

    // Catches: a worktree named after search words that never matched an issue
    @Test func freeTextKeepsCreateDisabledUntilAnIssueIsPicked() {
        var form = found([Self.login])
        #expect(!form.canCreate)

        form.pick(Self.login)
        #expect(form.canCreate)
        form.edit("ACME-12/fix-login-2")
        #expect(!form.canCreate)
    }

    @Test func returnWithoutAListIsLeftToCreate() {
        var form = typed("login")

        let picked = form.pickHighlighted()

        #expect(!picked)
    }

    @Test func escapeClosesTheListUntilTheNextEdit() {
        var form = found([Self.login], for: "login")

        let closed = form.dismissSuggestions()
        let closedAgain = form.dismissSuggestions()

        #expect(closed)
        #expect(!closedAgain)
        #expect(form.suggestions.isEmpty)
        form.edit("login ")
        form.showSearch(.success([Self.login]), for: "login")
        #expect(form.suggestions == [Self.login])
    }

    @Test func aFailedSearchSaysWhyBelowTheField() {
        var form = typed("login")
        form.showSearch(.failure(IssueError("Jira asked Kelpie to slow down")), for: "login")

        #expect(form.note == "Jira asked Kelpie to slow down")
        #expect(form.settingsSection == nil)
        #expect(!form.isSearching)
    }

    // Catches: Smart without credentials giving no hint, or the hint leaking into Name
    @Test func smartWithoutATrackerSaysSoWithTheSettingsToOpen() {
        var form = WorktreeForm(project: ProjectID(rawValue: 3), hasTracker: false)
        form.trackerIsNotSetUp(Self.setup)
        form.select(.smart)

        #expect(form.note == Self.setup.description)
        #expect(form.settingsSection == "jira")
        form.select(.name)
        #expect(form.note == nil)
        #expect(form.settingsSection == nil)
    }

    @Test func aPickedSummaryWinsOverAnOlderFailure() {
        var form = typed("login")
        form.showSearch(.failure(IssueError("Jira could not be reached")), for: "login")
        form.edit("login!")
        form.showSearch(.success([Self.login]), for: "login!")

        let picked = form.pickHighlighted()

        #expect(picked)
        #expect(form.note == "Fix login")
    }
}
