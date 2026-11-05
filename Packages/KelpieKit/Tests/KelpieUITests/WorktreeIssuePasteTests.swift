import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
private final class LookupGate {
    typealias Answer = Result<JiraIssueBranch, CommandError>

    private(set) var asked: [String] = []
    private var waiting: [CheckedContinuation<Answer, Never>] = []

    func lookUp(_ text: String) async -> Answer {
        asked.append(text)
        return await withCheckedContinuation { waiting.append($0) }
    }

    func answer(_ answer: Answer) {
        waiting.removeFirst().resume(returning: answer)
    }
}

@MainActor
struct WorktreeIssuePasteTests {
    private static let link = "https://acme.atlassian.net/browse/ACME-12"
    private static let found = JiraIssueBranch(branch: "ACME-12/fix-login", summary: "Fix login", note: nil)

    private let field = NSTextField(string: "")
    private let note = NSTextField(wrappingLabelWithString: "")
    private let create = NSButton(title: "Create", target: nil, action: nil)
    private let gate = LookupGate()

    private func makePaste(startingWith text: String = "") -> WorktreeIssuePaste {
        field.stringValue = text
        let gate = gate
        return WorktreeIssuePaste(field: field, note: note, create: create, lookUp: { await gate.lookUp($0) })
    }

    private func edit(_ paste: WorktreeIssuePaste, to text: String) async {
        field.stringValue = text
        paste.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
        await settle()
    }

    private func settle() async {
        for _ in 0 ..< 40 {
            await Task.yield()
        }
    }

    // Catches: a link pasted over a longer text never looked up, leaving Create disabled with no reason
    @Test func aLinkPastedOverALongerTextIsLookedUp() async {
        let paste = makePaste(startingWith: "a-long-branch-name-typed-before-the-link-was-pasted-over-it")
        await edit(paste, to: Self.link)

        #expect(gate.asked == [Self.link])
        #expect(!create.isEnabled)
        #expect(!note.stringValue.isEmpty)
    }

    // Catches: a late answer for a pasted link overwriting the text typed after it
    @Test func aLateAnswerDoesNotOverwriteNewerText() async {
        let paste = makePaste()
        await edit(paste, to: Self.link)
        await edit(paste, to: "my-name")
        gate.answer(.success(Self.found))
        await settle()

        #expect(field.stringValue == "my-name")
        #expect(create.isEnabled)
        #expect(note.stringValue.isEmpty)
    }

    // Catches: an answer arriving after the sheet closed still writing into the field
    @Test func anAnswerAfterTheSheetClosedIsDropped() async {
        let paste = makePaste()
        await edit(paste, to: Self.link)
        paste.cancel()
        gate.answer(.success(Self.found))
        await settle()

        #expect(field.stringValue == Self.link)
        #expect(!create.isEnabled)
    }

    // Catches: Create enabled for a link Jira could not resolve, so the raw link reaches git
    @Test func anUnresolvedLinkKeepsCreateDisabledWithTheReason() async {
        let paste = makePaste()
        await edit(paste, to: Self.link)
        #expect(!create.isEnabled)
        gate.answer(.failure(.invalidArguments("ACME-12 does not exist or you cannot see it")))
        await settle()

        #expect(!create.isEnabled)
        #expect(field.stringValue == Self.link)
        #expect(note.stringValue == "ACME-12 does not exist or you cannot see it")
    }

    // Catches: a resolved link left in the field, or Create still disabled after it resolved
    @Test func aResolvedLinkReplacesTheTextAndEnablesCreate() async {
        let paste = makePaste()
        await edit(paste, to: Self.link)
        gate.answer(.success(Self.found))
        await settle()

        #expect(field.stringValue == "ACME-12/fix-login")
        #expect(create.isEnabled)
        #expect(note.stringValue == "Fix login")
    }

    // Catches: a plain name looked up as an issue, or Create disabled for it
    @Test func aPlainNameIsNeitherLookedUpNorBlocked() async {
        let paste = makePaste()
        await edit(paste, to: "fix the login page")

        #expect(gate.asked.isEmpty)
        #expect(create.isEnabled)
    }

    // Catches: a bare key typed one character at a time looked up on every keystroke
    @Test func aBareKeyTypedOneCharacterAtATimeIsNeverLookedUp() async {
        let paste = makePaste()
        var typed = ""
        for character in "ACME-12" {
            typed.append(character)
            await edit(paste, to: typed)
        }

        #expect(gate.asked.isEmpty)
        #expect(create.isEnabled)
        #expect(note.stringValue.isEmpty)
    }

    // Catches: a stale answer for an earlier keystroke of a typed link replacing the link being typed
    @Test func theAnswerForAnEarlierKeystrokeOfATypedLinkIsDropped() async {
        let paste = makePaste()
        await edit(paste, to: "https://acme.atlassian.net/browse/ACME-1")
        await edit(paste, to: Self.link)
        gate.answer(.success(JiraIssueBranch(branch: "ACME-1/other", summary: "Other", note: nil)))
        await settle()

        #expect(field.stringValue == Self.link)
        #expect(!create.isEnabled)
        gate.answer(.success(Self.found))
        await settle()
        #expect(field.stringValue == "ACME-12/fix-login")
        #expect(create.isEnabled)
    }

    // Catches: deleting a link down to plain text leaving Create disabled or the lookup message on screen
    @Test func deletingALinkDownToAPlainNameEnablesCreateAndClearsTheNote() async {
        let paste = makePaste()
        await edit(paste, to: Self.link)
        await edit(paste, to: "https:/")

        #expect(create.isEnabled)
        #expect(note.stringValue.isEmpty)
        gate.answer(.failure(.invalidArguments("late")))
        await settle()
        #expect(note.stringValue.isEmpty)
    }

    // Catches: a link pasted with a trailing newline or in angle brackets skipping the lookup
    @Test(arguments: ["<https://acme.atlassian.net/browse/ACME-12>", "https://acme.atlassian.net/browse/ACME-12\n"])
    func aWrappedOrPaddedLinkPastedOverTextIsLookedUp(pasted: String) async {
        let paste = makePaste(startingWith: "some longer text that is replaced by the paste")
        await edit(paste, to: pasted)

        #expect(gate.asked == [pasted])
        #expect(!create.isEnabled)
    }

    // Catches: editing a resolved link back into a link leaving Create enabled
    @Test func editingTheResolvedTextBackIntoALinkDisablesCreateAgain() async {
        let paste = makePaste()
        await edit(paste, to: Self.link)
        gate.answer(.success(Self.found))
        await settle()
        await edit(paste, to: "https://acme.atlassian.net/browse/ACME-1")

        #expect(!create.isEnabled)
    }
}
