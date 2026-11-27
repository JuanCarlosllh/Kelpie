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

    @Test func codeLongerThanTheEditorsBudgetStaysPlain() throws {
        let code = try code("```swift\n" + String(repeating: "let value = 1\n", count: 170_000) + "```")

        #expect(code.length > 2 << 20)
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

    @Test func headingsStepDownInSizeAndOnlyOneAfterOtherTextHasRoomAboveIt() throws {
        guard case let .text(text) = try #require(segments("# One\n\nBody text.\n\n## Two\n\nMore.\n\n### Three").first) else { return }
        let string = text.string as NSString
        func style(of word: String) -> NSParagraphStyle? {
            text.attribute(.paragraphStyle, at: string.range(of: word).location, effectiveRange: nil) as? NSParagraphStyle
        }
        func size(of word: String) -> CGFloat {
            (text.attribute(.font, at: string.range(of: word).location, effectiveRange: nil) as? NSFont)?.pointSize ?? 0
        }

        #expect(size(of: "One") > size(of: "Two"))
        #expect(size(of: "Two") > size(of: "Three"))
        #expect(size(of: "Three") >= size(of: "Body"))
        #expect(style(of: "One")?.paragraphSpacingBefore == 0)
        #expect(style(of: "Two")?.paragraphSpacingBefore ?? 0 > 0)
        #expect(style(of: "Three")?.paragraphSpacingBefore ?? 0 > 0)
        #expect(style(of: "Body")?.lineSpacing ?? 0 > 2)
    }

    @Test func aTableMarksTheLinesBetweenItsRows() throws {
        guard case let .table(table) = try #require(segments("| Issue | State |\n|---|---|\n| KEL-1 | Open |\n| KEL-2 | Done |").first) else {
            Issue.record("expected a table")
            return
        }
        let string = table.string as NSString

        #expect(table.attribute(.replyRowRule, at: NSMaxRange(string.range(of: "Open")), effectiveRange: nil) != nil)
        #expect(table.attribute(.replyRowRule, at: string.range(of: "Done").location, effectiveRange: nil) == nil)
    }

    @Test func checklistItemsShowABoxForTheirStateInPlaceOfTheirBrackets() throws {
        guard case let .text(text) = try #require(segments("- [x] Done\n- [ ] Todo\n- Plain").first) else { return }
        let string = text.string as NSString
        func box(before word: String) -> String? {
            (text.attribute(.replyChip, at: string.range(of: word).location - 2, effectiveRange: nil) as? ReplyChip)?.symbol
        }

        #expect(text.string == "\t\u{202F}\tDone\n\t\u{202F}\tTodo\n\t•\tPlain")
        #expect(box(before: "Done") == "checkmark.square.fill")
        #expect(box(before: "Todo") == "square")
    }

    @Test(arguments: [
        ("NOTE", CalloutKind.note, "Note"), ("tip", .tip, "Tip"), ("IMPORTANT", .important, "Important"),
        ("WARNING", .warning, "Warning"), ("CAUTION", .caution, "Caution"),
    ])
    func aGitHubAlertBecomesACalloutOfItsKind(marker: String, kind: CalloutKind, title: String) throws {
        let parts = segments("Before.\n\n> [!\(marker)]\n> The migration drops the old cache.\n\nAfter.")

        try #require(parts.count == 3)
        guard case let .callout(found, text) = parts[1] else {
            Issue.record("expected a callout between two texts")
            return
        }
        #expect(found == kind)
        #expect(text.string == "\u{202F}\(title)\u{2028}The migration drops the old cache.")
        #expect((text.attribute(.replyChip, at: 0, effectiveRange: nil) as? ReplyChip)?.symbol == kind.symbol)
        #expect(NSImage(systemSymbolName: kind.symbol, accessibilityDescription: nil) != nil)
    }

    @Test func aQuoteWithoutAMarkerStaysAQuote() throws {
        guard case let .text(text) = try #require(segments("> Just a [!thought] here.").first) else { return }

        #expect(text.string == "Just a [!thought] here.")
        #expect(text.attribute(.replyQuote, at: 0, effectiveRange: nil) != nil)
    }

    @Test func aNumberedListHangsItsTextPastTheWidestMarker() throws {
        guard case let .text(text) = try #require(segments((1 ... 12).map { "\($0). item" }.joined(separator: "\n")).first) else { return }

        let style = try #require(text.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        let widest = ("12." as NSString).size(withAttributes: [.font: ReplyStyle.marker]).width
        #expect(style.headIndent >= widest + ReplyStyle.markerGap)
        #expect(style.tabStops.map(\.alignment) == [.right, .left])
    }
}
