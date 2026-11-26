import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct ReplyTextTests {
    private static let worker = TerminalID(rawValue: 7)

    private static func context(needsYou: Bool = false) -> ReplyContext {
        var context = ReplyContext()
        context.names = [.init(text: "KEL-12", terminal: worker)]
        context.workers[worker] = .init(needsYou: needsYou, jiraKey: "KEL-12", jiraStatus: "In Review")
        context.pullRequests = [.init(number: 412, path: "acme/kelpie/pull/412", status: "Checks pending")]
        return context
    }

    private func inline(_ text: String, context: ReplyContext = ReplyContext(), labelled: Bool = true) -> NSAttributedString {
        ReplyInline(context: context).attributed(text, labelled: labelled)
    }

    private func segments(_ markdown: String, context: ReplyContext = ReplyContext()) -> [ReplySegment] {
        ReplyComposer(inline: ReplyInline(context: context)).segments(of: MarkdownBlocks.parse(markdown))
    }

    @Test func plainTextSkipsTheParserAndKeepsItsWords() {
        #expect(inline("Nothing to mark up here.").string == "Nothing to mark up here.")
    }

    @Test func strongTextIsBoldAndCodeIsMarked() throws {
        let text = inline("a **bold** and `code` word")

        #expect(text.string == "a bold and code word")
        let bold = try #require(text.attribute(.font, at: 2, effectiveRange: nil) as? NSFont)
        #expect(bold.fontDescriptor.symbolicTraits.contains(.bold))
        #expect(text.attribute(.replyCode, at: 11, effectiveRange: nil) != nil)
        #expect(text.attribute(.replyCode, at: 0, effectiveRange: nil) == nil)
    }

    @Test func inlineCodeAndChipsAreRoundedFillsRatherThanATextBackground() throws {
        let text = inline("run `make` on https://example.com/a and https://example.com/b")
        let code = (text.string as NSString).range(of: "make")
        let first = (text.string as NSString).range(of: "example.com/a")
        let second = (text.string as NSString).range(of: "example.com/b")

        #expect(text.attribute(.backgroundColor, at: code.location, effectiveRange: nil) == nil)
        #expect(text.attribute(.backgroundColor, at: first.location, effectiveRange: nil) == nil)
        var chip = NSRange()
        let firstChip = try #require(text.attribute(.replyChip, at: first.location, effectiveRange: &chip) as? ReplyChip)
        let secondChip = try #require(text.attribute(.replyChip, at: second.location, effectiveRange: nil) as? ReplyChip)
        #expect(firstChip !== secondChip)
        #expect(NSMaxRange(chip) == NSMaxRange(first) + 1)
    }

    @Test func aLineBreakInsideABlockStaysInItsParagraph() {
        #expect(inline("one\ntwo").string == "one\u{2028}two")
    }

    @Test func aWorkerBecomesAChipThatSaysItsStatusOnce() throws {
        let text = inline("KEL-12 is done, see KEL-12.", context: Self.context())

        #expect(text.string == "\u{202F}KEL-12\u{2009} · In Review is done, see \u{202F}KEL-12\u{2009}.")
        let link = try #require(text.attribute(.link, at: 1, effectiveRange: nil) as? URL)
        #expect(ReplyInline.worker(in: link) == Self.worker)
    }

    @Test func aWorkerThatNeedsTheUserSaysSo() {
        #expect(inline("KEL-12 waits.", context: Self.context(needsYou: true)).string == "\u{202F}KEL-12\u{2009} · needs you waits.")
    }

    @Test func aTableCellSaysNoStatus() {
        #expect(inline("KEL-12", context: Self.context(), labelled: false).string == "\u{202F}KEL-12\u{2009}")
    }

    @Test func aNameInsideCodeStaysText() {
        let text = inline("run `kelpie worker show KEL-12` now", context: Self.context())

        #expect(text.string == "run kelpie worker show KEL-12 now")
    }

    @Test func aPullRequestLinkReadsAsItsRepositoryNumberAndStatus() {
        let text = inline("See https://github.com/acme/kelpie/pull/412/files.", context: Self.context())

        #expect(text.string == "See \u{202F}kelpie#412\u{2009} · Checks pending.")
    }

    @Test(arguments: [
        ("https://acme.atlassian.net/browse/KEL-12", "KEL-12", "ticket"),
        ("https://acme.atlassian.net/jira/software/projects/KEL/boards/1?selectedIssue=KEL-7", "KEL-7", "ticket"),
        ("https://github.com/acme/kelpie/pull/412", "kelpie#412", "arrow.triangle.pull"),
        ("https://github.com/acme/kelpie/issues/7", "kelpie#7", "smallcircle.filled.circle"),
        ("https://github.com/acme/kelpie/commit/8f3a2c1d9e0b", "kelpie@8f3a2c1", "circle.and.line.horizontal"),
        ("https://github.com/acme/kelpie/blob/main/Sources/Reader.swift#L42", "Reader.swift:42", "doc.text"),
        ("https://acme.atlassian.net/wiki/spaces/ENG/pages/123/Release+Checklist", "Release Checklist", "doc.richtext"),
        ("https://example.com/docs/setup", "example.com/docs/setup", "globe"),
    ])
    func aLinkReadsAsWhatItPointsToWithTheIconOfItsKind(link: String, title: String, symbol: String) throws {
        let text = inline("See \(link) now")

        #expect(text.string == "See \u{202F}\(title)\u{2009} now")
        let chip = try #require(text.attribute(.replyChip, at: 4, effectiveRange: nil) as? ReplyChip)
        #expect(chip.symbol == symbol)
        #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil)
    }

    private static func jiraContext(status: String = "In Progress", category: IssueStatusCategory = .inProgress) -> ReplyContext {
        var context = ReplyContext()
        context.jiraSite = "acme.atlassian.net"
        context.jiraIssues = [JiraIssueKey("KEL-12")!: .init(summary: "Fix login timeout", status: status, category: category, icon: nil)]
        return context
    }

    @Test(arguments: [(IssueStatusCategory.toDo, StatusTint.gray), (.inProgress, .blue), (.done, .green)])
    func aJiraChipOnTheSiteShowsItsSummaryAndAStatusColouredByItsCategory(category: IssueStatusCategory, tint: StatusTint) throws {
        let text = inline("See https://acme.atlassian.net/browse/KEL-12 now", context: Self.jiraContext(status: "Doing", category: category))

        #expect(text.string == "See \u{202F}KEL-12 Fix login timeout\u{2009}\u{2009}Doing\u{2009}\u{2009} now")
        let key = (text.string as NSString).range(of: "KEL-12")
        let status = (text.string as NSString).range(of: "Doing")
        let chip = try #require(text.attribute(.replyChip, at: key.location, effectiveRange: nil) as? ReplyChip)
        #expect(text.attribute(.replyChip, at: status.location, effectiveRange: nil) as? ReplyChip === chip)
        #expect((text.attribute(.replyLozenge, at: status.location, effectiveRange: nil) as? ReplyLozenge)?.tint == tint)
        #expect(text.attribute(.link, at: key.location, effectiveRange: nil) != nil)
        #expect(text.attribute(.link, at: status.location, effectiveRange: nil) == nil)
    }

    @Test func aJiraLinkOnAnotherSiteStaysOffline() {
        let text = inline("See https://other.atlassian.net/browse/KEL-12 now", context: Self.jiraContext())

        #expect(text.string == "See \u{202F}KEL-12\u{2009} now")
    }

    private static func gitHubContext() -> ReplyContext {
        var context = ReplyContext()
        context.gitHubItems = [
            GitHubNumber(owner: "acme", repository: "kelpie", number: 412): .init(
                kind: .pullRequest, title: "Add link chips", state: .merged, author: "alice", updated: nil, checks: .passed,
            ),
            GitHubNumber(owner: "acme", repository: "kelpie", number: 7): .init(
                kind: .issue, title: "Chips look flat", state: .open, author: "bob", updated: nil, checks: nil,
            ),
        ]
        return context
    }

    @Test(arguments: [
        ("https://github.com/acme/kelpie/pull/412", "kelpie#412 Add link chips", "Merged", StatusTint.purple),
        ("https://github.com/Acme/Kelpie/issues/7", "Kelpie#7 Chips look flat", "Open", .green),
    ])
    func aGitHubChipShowsItsTitleAndAStateColouredAsGitHubColoursIt(link: String, title: String, state: String, tint: StatusTint) {
        let text = inline("See \(link) now", context: Self.gitHubContext())

        #expect(text.string == "See \u{202F}\(title)\u{2009}\u{2009}\(state)\u{2009}\u{2009} now")
        let label = (text.string as NSString).range(of: state)
        #expect((text.attribute(.replyLozenge, at: label.location, effectiveRange: nil) as? ReplyLozenge)?.tint == tint)
    }

    @Test func aChipWithLiveDataCarriesTheCardItsHoverShowsAndAnOfflineChipNone() throws {
        var context = Self.gitHubContext()
        context.jiraSite = "acme.atlassian.net"
        context.jiraIssues = Self.jiraContext().jiraIssues
        let text = inline(
            "https://acme.atlassian.net/browse/KEL-12 https://github.com/acme/kelpie/pull/412 https://github.com/acme/kelpie/pull/9",
            context: context,
        )
        func card(at word: String) -> ReplyCard? {
            let location = (text.string as NSString).range(of: word).location
            return (text.attribute(.replyChip, at: location, effectiveRange: nil) as? ReplyChip)?.card
        }

        guard case let .jira(key, issue) = try #require(card(at: "KEL-12")) else {
            Issue.record("expected a Jira card")
            return
        }
        #expect(key.rawValue == "KEL-12")
        #expect(issue.summary == "Fix login timeout")
        guard case let .gitHub(reference, item) = try #require(card(at: "kelpie#412")) else {
            Issue.record("expected a GitHub card")
            return
        }
        #expect(reference == "acme/kelpie#412")
        #expect(item.title == "Add link chips")
        #expect(card(at: "kelpie#9") == nil)
    }

    @Test func aLinkToAnotherGitHubHostStaysOffline() {
        let text = inline("See https://github.acme.com/acme/kelpie/pull/412 now", context: Self.gitHubContext())

        #expect(text.string == "See \u{202F}kelpie#412\u{2009} now")
    }

    @Test func aChipMovesToTheNextLineWhole() throws {
        let text =
            NSMutableAttributedString(
                attributedString: inline("Some words before https://acme.atlassian.net/wiki/spaces/ENG/pages/1/Release+Checklist+For+November"),
            )
        let stack = TextStack(text, wrappingAt: 260)
        let view = stack.view(of: stack.pages[0])
        let layout = try #require(view.layoutManager)
        let chip = (text.string as NSString).range(of: "Release")
        let end = (text.string as NSString).range(of: "November")

        let first = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: chip.location), effectiveRange: nil)
        let last = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: NSMaxRange(end) - 1), effectiveRange: nil)
        #expect(first.minY == last.minY)
        #expect(first.minY > 0)
    }

    @Test func textBlocksJoinIntoOneSegmentAndABoxSplitsThem() throws {
        let parts = segments("# Title\n\nFirst.\n\n- one\n- two\n\n```swift\nlet a = 1\n```\n\nLast.")

        try #require(parts.count == 3)
        guard case let .text(first) = parts[0], case let .code(language, code) = parts[1], case let .text(last) = parts[2] else {
            Issue.record("expected text, code, text")
            return
        }
        #expect(first.string == "Title\nFirst.\n\t•\tone\n\t•\ttwo")
        #expect(language == "swift")
        #expect(code.string == "let a = 1")
        #expect(last.string == "Last.")
    }

    private func code(_ markdown: String) throws -> NSAttributedString {
        guard case let .code(_, code) = try #require(segments(markdown).first) else { throw CodeMissing() }
        return code
    }

    private struct CodeMissing: Error {}

    private func colour(of word: String, in code: NSAttributedString) -> NSColor? {
        let range = (code.string as NSString).range(of: word)
        return code.attribute(.foregroundColor, at: range.location, effectiveRange: nil) as? NSColor
    }

    @Test(arguments: ["swift", "Swift", "js", "javascript"])
    func aKeywordInAKnownLanguageTakesTheEditorsKeywordColour(language: String) throws {
        let code = try code("```\(language)\nlet value = 1\n```")

        #expect(colour(of: "let", in: code) == .systemPink)
        #expect(colour(of: "value", in: code) != .systemPink)
    }

    @Test(arguments: ["", "brainfuck"])
    func codeWithoutAKnownLanguageStaysPlain(language: String) throws {
        let code = try code("```\(language)\nlet value = \"text\"\n```")

        #expect(colour(of: "let", in: code) == .labelColor)
        #expect(colour(of: "text", in: code) == .labelColor)
    }

    @Test func codeWithAVeryLongLineStaysPlain() throws {
        let code = try code("```swift\nlet value = \"\(String(repeating: "x", count: 12000))\"\n```")

        #expect(colour(of: "let", in: code) == .labelColor)
    }

    @Test func aDiffColoursAddedAndRemovedLines() throws {
        let code = try code("```diff\n-let old = 1\n+let new = 2\n unchanged\n```")

        #expect(colour(of: "old", in: code) == .systemRed)
        #expect(colour(of: "new", in: code) == .systemGreen)
        #expect(colour(of: "unchanged", in: code) == .labelColor)
    }

    @Test func theLastParagraphOfATextAddsNoSpaceBelowIt() throws {
        guard case let .text(text) = try #require(segments("One.\n\nTwo.").first) else { return }

        let first = try #require(text.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        let last = try #require(text.attribute(.paragraphStyle, at: text.length - 1, effectiveRange: nil) as? NSParagraphStyle)
        #expect(first.paragraphSpacing == ReplyStyle.blockSpacing)
        #expect(last.paragraphSpacing == 0)
    }

    @Test func aTableIsOneParagraphPerRowWithATabBetweenCells() throws {
        guard case let .table(table) = try #require(segments("| Issue | State |\n|---|---|\n| KEL-1 | Open |\n| KEL-2 | Done |").first) else {
            Issue.record("expected a table")
            return
        }

        #expect(table.string == "Issue\tState\n\u{00A0}\nKEL-1\tOpen\nKEL-2\tDone")
        let style = try #require(table.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        #expect(style.tabStops.count == 1)
        #expect(table.attribute(.replyRule, at: 12, effectiveRange: nil) != nil)
    }

    @Test func aNumberedListHangsItsTextPastTheWidestMarker() throws {
        guard case let .text(text) = try #require(segments((1 ... 12).map { "\($0). item" }.joined(separator: "\n")).first) else { return }

        let style = try #require(text.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        let widest = ("12." as NSString).size(withAttributes: [.font: ReplyStyle.marker]).width
        #expect(style.headIndent >= widest + ReplyStyle.markerGap)
        #expect(style.tabStops.map(\.alignment) == [.right, .left])
    }
}
