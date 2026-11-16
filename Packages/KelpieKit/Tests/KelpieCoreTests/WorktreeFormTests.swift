import KelpieCore
import Testing

struct WorktreeFormTests {
    private static let link = "https://acme.atlassian.net/jira/software/projects/ACME/boards/1?selectedIssue=ACME-12"
    private static let browse = "https://acme.atlassian.net/browse/ACME-12"
    private static let found = JiraIssueBranch(branch: "ACME-12/fix-login", summary: "Fix login", note: nil)
    private let project = ProjectID(rawValue: 3)

    private func form(in segment: WorktreeForm.Segment) -> WorktreeForm {
        WorktreeForm(project: project, hasTracker: true, lastSegment: segment)
    }

    @Test(arguments: [
        ("ACME-1/fix\r\nlogin\n", "ACME-1/fixlogin"),
        ("a:b~c^d?e*f[g\\h", "abcdefgh"),
        ("fix: login?", "fix login"),
        ("tab\there", "tabhere"),
    ])
    func refusedCharactersAndLineBreaksAreLeftOutOfAName(typed: String, kept: String) {
        var form = form(in: .name)
        form.edit(typed)

        #expect(form.text == kept)
    }

    // Catches: the colon and question mark of a link dropped, so the link can no longer be read
    @Test func aLinkStaysWholeInSmart() {
        var form = form(in: .smart)
        form.edit(Self.link)

        #expect(form.text == Self.link)
    }

    @Test(arguments: [link, "ACME-12", " ACME-12\n"])
    func aLinkOrKeyPastedInNameSwitchesToSmartWithTheTextKept(pasted: String) {
        var form = form(in: .name)
        form.edit("old")
        form.edit(pasted)

        #expect(form.segment == .smart)
        #expect(form.text == WorktreeForm.accepted(pasted))
        form.select(.name)
        #expect(form.text == "old")
    }

    // Catches: a name that happens to look like a key, typed one key at a time, pulled into Smart
    @Test func aKeyTypedOneCharacterAtATimeStaysInName() {
        var form = form(in: .name)
        var typed = ""
        for character in "ACME-12" {
            typed.append(character)
            form.edit(typed)
        }

        #expect(form.segment == .name)
        #expect(form.text == "ACME-12")
    }

    // Catches: a link pasted over a longer text never looked up, leaving Create disabled with no reason
    @Test func aLinkInSmartIsLookedUpWhileCreateWaits() {
        var form = form(in: .smart)
        form.edit("a-long-branch-name-typed-before-the-link-was-pasted-over-it")
        form.edit(Self.browse)

        #expect(form.lookup == Self.browse)
        #expect(form.note == "Looking up the issue…")
        #expect(!form.canCreate)
    }

    @Test func aResolvedLinkBecomesTheIssueBranchWithItsSummary() {
        var form = form(in: .smart)
        form.edit(Self.browse)
        form.resolve(Self.browse, with: .success(Self.found))

        #expect(form.text == "ACME-12/fix-login")
        #expect(form.note == "Fix login")
        #expect(form.lookup == nil)
        #expect(form.canCreate)
    }

    @Test func aKeyJiraCannotAnswerShowsWhyItIsUsedAsTheName() {
        var form = form(in: .smart)
        form.edit("ACME-12")
        form.resolve("ACME-12", with: .success(JiraIssueBranch(branch: "ACME-12", summary: nil, note: "Jira is down")))

        #expect(form.text == "ACME-12")
        #expect(form.note == "Jira is down")
    }

    // Catches: Create enabled for a link Jira could not resolve, so the raw link reaches git
    @Test(arguments: [
        ("ACME-12 does not exist or you cannot see it", "ACME-12 does not exist or you cannot see it"),
        (nil, "the issue could not be looked up"),
    ])
    func anUnresolvedLinkKeepsCreateDisabledWithTheReason(given: String?, reason: String) {
        var form = form(in: .smart)
        form.edit(Self.browse)
        form.resolve(Self.browse, with: .failure(given.map(CommandError.invalidArguments) ?? .unknown(CommandID(rawValue: "x"))))

        #expect(form.text == Self.browse)
        #expect(form.note == reason)
        #expect(form.lookup == nil)
        #expect(!form.canCreate)
    }

    // Catches: a late answer for a pasted link overwriting the text typed after it
    @Test func anAnswerForOlderTextIsDropped() {
        var form = form(in: .smart)
        form.edit(Self.browse)
        form.edit("my-name")
        form.resolve(Self.browse, with: .success(Self.found))

        #expect(form.text == "my-name")
        #expect(form.note == nil)
    }

    @Test func aPastedKeyIsLookedUpButATypedOneIsNot() {
        var pasted = form(in: .smart)
        pasted.edit("ACME-12")
        #expect(pasted.lookup == "ACME-12")
        #expect(pasted.canCreate)

        var typed = form(in: .smart)
        for count in 1 ... 7 {
            typed.edit(String("ACME-12".prefix(count)))
        }
        #expect(typed.lookup == nil)
        #expect(typed.note == nil)
    }

    // Catches: deleting a link down to plain text leaving the lookup message on screen
    @Test func deletingALinkDownToPlainTextClearsTheNote() {
        var form = form(in: .smart)
        form.edit(Self.browse)
        form.edit("https:/")

        #expect(form.lookup == nil)
        #expect(form.note == nil)
    }

    // Catches: Jira being down blocking a key the user typed by hand
    @Test func aKeyTypedInSmartCanBeCreatedWithoutAnAnswer() {
        var form = form(in: .smart)
        for count in 1 ... 7 {
            form.edit(String("ACME-12".prefix(count)))
        }

        #expect(form.canCreate)
        #expect(form.arguments == ["project": "3", "issue": "ACME-12"])
    }

    // Catches: an answer that arrives while Name is shown leaving Smart stuck on Looking up
    @Test func anAnswerThatArrivesInNameStillResolvesSmart() {
        var form = form(in: .smart)
        form.edit(Self.browse)
        form.select(.name)
        #expect(form.note == nil)
        form.resolve(Self.browse, with: .success(Self.found))
        form.select(.smart)

        #expect(form.text == "ACME-12/fix-login")
        #expect(form.note == "Fix login")
        #expect(form.lookup == nil)
    }

    @Test func createWaitsForAName() {
        var form = form(in: .name)
        #expect(!form.canCreate)
        form.edit(" \n ")
        #expect(!form.canCreate)
        form.edit("x")
        #expect(form.canCreate)
    }

    @Test(arguments: [
        (WorktreeForm.Segment.name, "  fix login  ", "name", "fix login"),
        (.name, "ACME-12", "name", "ACME-12"),
        (.smart, "ACME-12", "issue", "ACME-12"),
    ])
    func theSheetSendsTheCreateArguments(segment: WorktreeForm.Segment, typed: String, key: String, value: String) {
        var form = form(in: segment)
        for count in 1 ... typed.count {
            form.edit(String(typed.prefix(count)))
        }
        form.project = ProjectID(rawValue: 7)

        #expect(form.arguments == ["project": "7", key: value])
    }

    @Test func aResolvedIssueIsSentAsTheBranchTheSheetShows() {
        var form = form(in: .smart)
        form.edit(Self.browse)
        form.resolve(Self.browse, with: .success(Self.found))

        #expect(form.arguments == ["project": "3", "name": "ACME-12/fix-login"])
    }

    @Test func aFailedCreationKeepsTheFormWithTheReasonUntilTheNextEdit() {
        var form = form(in: .name)
        form.edit("fix-login")
        form.startCreating()
        #expect(form.isCreating)
        #expect(!form.canCreate)

        form.fail("the branch fix-login already exists")
        #expect(!form.isCreating)
        #expect(form.failure == "the branch fix-login already exists")
        #expect(form.text == "fix-login")
        #expect(form.canCreate)

        form.edit("fix-login-2")
        #expect(form.failure == nil)
    }

    @Test func eachSegmentKeepsItsOwnText() {
        var form = form(in: .name)
        form.edit("fix-login")
        form.select(.smart)
        #expect(form.text == "")
        form.select(.name)
        #expect(form.text == "fix-login")
    }

    @Test func theSheetOpensInSmartWhenATrackerIsSetUpAndInNameOtherwise() {
        #expect(WorktreeForm(project: project, hasTracker: true).segment == .smart)
        #expect(WorktreeForm(project: project, hasTracker: false).segment == .name)
    }

    @Test func theLastSegmentOfTheSessionWinsOverTheDefault() {
        #expect(WorktreeForm(project: project, hasTracker: true, lastSegment: .name).segment == .name)
        #expect(WorktreeForm(project: project, hasTracker: false, lastSegment: .branch).segment == .branch)
    }

    // Catches: the sheet opening in a Smart that cannot work after the tracker was removed
    @Test func aRememberedSmartOpensInNameWithoutATracker() {
        #expect(WorktreeForm(project: project, hasTracker: false, lastSegment: .smart).segment == .name)
    }
}
