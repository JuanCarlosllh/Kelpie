import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

@MainActor
struct ReplyLayoutTests {
    private static func text(lines: Int) -> NSAttributedString {
        NSAttributedString(string: (0 ..< lines).map { "line \($0)" }.joined(separator: "\n"), attributes: [.font: ReplyStyle.body])
    }

    @Test func aLongTextComesInPagesThatFollowEachOther() {
        let stack = TextStack(Self.text(lines: 200), wrappingAt: 400)

        #expect(stack.pages.count > 1)
        #expect(stack.pages.allSatisfy { $0.height <= TextStack.pageHeight })
        var bottom: CGFloat = 0
        for page in stack.pages {
            #expect(page.top == bottom)
            bottom += page.height
        }
        #expect(stack.size.height == bottom)
    }

    @Test func aShortTextIsOnePageAndKnowsHowWideItIs() {
        let stack = TextStack(Self.text(lines: 1), wrappingAt: 400)

        #expect(stack.pages.count == 1)
        #expect(stack.size.width == 400)
        #expect(stack.usedWidth > 0 && stack.usedWidth < 100)
    }

    @Test func thePagesOfATextShareOneSelection() {
        let stack = TextStack(Self.text(lines: 200), wrappingAt: 400)
        let first = stack.view(of: stack.pages[0])
        let second = stack.view(of: stack.pages[1])

        first.setSelectedRange(NSRange(location: 0, length: 4))

        #expect(second.selectedRange() == NSRange(location: 0, length: 4))
        #expect(stack.view(of: stack.pages[0]) === first)
    }

    @Test func aReplyStacksItsPartsWithTheBlockSpacingBetweenThem() {
        let layout = ReplyLayout([.text(Self.text(lines: 2)), .code(language: "swift", Self.text(lines: 3)), .table(Self.text(lines: 2))], width: 500)

        #expect(layout.parts.count == 3)
        #expect(layout.parts[0].top == 0)
        #expect(layout.parts[1].top == layout.parts[0].height + ReplyStyle.blockSpacing)
        #expect(layout.parts[2].top == layout.parts[1].top + layout.parts[1].height + ReplyStyle.blockSpacing)
        #expect(layout.height == layout.parts[2].top + layout.parts[2].height)
    }

    @Test func aTableBoxTintsItsHeaderRowAndACodeBoxNone() throws {
        let markdown = "| Issue | State |\n|---|---|\n| KEL-1 | Open |"
        guard case let .table(text) = try #require(ReplyComposer(inline: ReplyInline(context: ReplyContext())).segments(of: MarkdownBlocks.parse(markdown))
            .first)
        else { return }

        let band = try #require(ReplyBox(text, title: nil).headerBand)
        #expect(band > ReplyStyle.boxPadding)
        #expect(band < ReplyBox(text, title: nil).height / 2)
        #expect(ReplyBox(Self.text(lines: 2), title: "swift").headerBand == nil)
    }

    @Test func aLongCodeBoxFoldsToItsFirstLinesAndStillCopiesThemAll() {
        let code = Self.text(lines: 45)

        let folded = ReplyBox(code, title: "swift")
        let open = ReplyBox(code, title: "swift", isOpen: true)
        let short = ReplyBox(Self.text(lines: 30), title: "swift")

        #expect(folded.fold?.lines == 45)
        #expect(folded.fold?.isOpen == false)
        #expect(open.fold?.isOpen == true)
        #expect(short.fold == nil)
        #expect(folded.height < open.height)
        #expect(folded.height > ReplyBox(Self.text(lines: 19), title: "swift").height)
        #expect(folded.height < ReplyBox(Self.text(lines: 22), title: "swift").height + ReplyBox.footer)
        #expect(folded.copied == code.string)
    }

    @Test func aLongMessageFoldsAndOpensWhenItsRowIsOpen() throws {
        let text = (1 ... 40).map { "line \($0) of a pasted log" }.joined(separator: "\n")
        let entry = ConversationEntry(id: "u", item: .user(text, nil))
        let layouts = ReplyLayouts()

        guard case let .message(folded) = try #require(layouts.layout(of: entry, width: 600, context: ReplyContext(), isOpen: false).parts.first).part,
              case let .message(open) = try #require(ReplyLayouts().layout(of: entry, width: 600, context: ReplyContext(), isOpen: true).parts.first).part
        else { return }

        #expect(folded.isFolded)
        #expect(!open.isFolded)
        #expect(folded.frame.height < open.frame.height / 2)
        #expect(try !Self.card("Short.").isFoldable)
    }

    @Test func aCalloutIsABoxAsWideAsTheReplyThatWrapsItsText() {
        let words = NSAttributedString(string: String(repeating: "word ", count: 120), attributes: [.font: ReplyStyle.body])
        let layout = ReplyLayout([.text(Self.text(lines: 1)), .callout(.warning, words)], width: 400)

        guard case let .callout(box) = layout.parts.last?.part else {
            Issue.record("expected a callout box")
            return
        }
        #expect(box.kind == .warning)
        #expect(box.text.size.width < 400)
        #expect(box.height > box.text.size.height)
        #expect(layout.height == layout.parts.last.map { $0.top + $0.height })
    }

    @Test func codeGetsAHeaderAndATableNone() {
        let code = ReplyBox(Self.text(lines: 2), title: "swift")
        let table = ReplyBox(Self.text(lines: 2), title: nil)

        #expect(code.height == table.height + ReplyStyle.boxHeader + 1)
        #expect(code.copied == "line 0\nline 1")
    }

    private static func card(_ text: String, width: CGFloat = 600) throws -> MessageCard {
        let layout = ReplyLayouts().layout(of: ConversationEntry(id: "u", item: .user(text, nil)), width: width, context: ReplyContext(), isOpen: false)
        guard case let .message(card) = try #require(layout.parts.first).part else { throw CardMissing() }
        #expect(layout.height == card.frame.height)
        return card
    }

    private struct CardMissing: Error {}

    @Test func aMessageCardHugsItsTextAtTheTrailingEdge() throws {
        let short = try Self.card("Hello")
        let long = try Self.card(String(repeating: "word ", count: 200))

        #expect(short.frame.maxX == 600)
        #expect(short.frame.width < 100)
        #expect(long.frame.minX >= MessageCard.lead && long.frame.minX < MessageCard.lead + 40)
        #expect(long.frame.height > short.frame.height)
    }

    @Test func aMessageCardRendersInlineMarkdownAndKeepsItsLineBreaks() throws {
        let card = try Self.card("Please check **this** and `that`\n- not a list\n\nThanks")

        #expect(Self.text(of: card.content) == "Please check this and that\u{2028}- not a list\u{2028}\u{2028}Thanks")
    }

    @Test func aFencedBlockInAMessageIsACodeBoxAcrossTheCard() throws {
        let card = try Self.card("Try this:\n```swift\nlet a = 1\n```\nThanks")

        #expect(card.content.parts.count == 3)
        guard case let .box(box) = card.content.parts[1].part else {
            Issue.record("expected a code box")
            return
        }
        #expect(box.title == "swift")
        #expect(card.frame.minX == MessageCard.lead)
    }

    @Test func toolsUnfoldToALinePerCall() {
        let calls = [ToolCall(name: "Bash", input: ["command": "gh pr view 1"]), ToolCall(name: "Read", input: ["file_path": "/a/b.swift"])]

        let folded = ToolsBox(calls, isOpen: false, width: 500)
        let open = ToolsBox(calls, isOpen: true, width: 500)

        #expect(folded.title == "Used 2 tools · Bash, Read")
        #expect(folded.height == ToolsBox.header)
        #expect(folded.lines == nil)
        #expect(open.height > folded.height)
    }

    private static func reply(_ id: String, _ text: String) -> ConversationEntry {
        ConversationEntry(id: id, item: .reply(text, nil), blocks: MarkdownBlocks.parse(text))
    }

    private static func context(pullRequestStatus: String, workerNeedsYou: Bool = false) -> ReplyContext {
        var context = ReplyContext()
        let worker = TerminalID(rawValue: 3)
        context.names = [.init(text: "KEL-9", terminal: worker)]
        context.workers[worker] = .init(needsYou: workerNeedsYou, jiraKey: "KEL-9", jiraStatus: nil)
        context.pullRequests = [.init(number: 412, path: "acme/kelpie/pull/412", status: pullRequestStatus)]
        return context
    }

    private static func text(of layout: ReplyLayout) -> String {
        layout.parts.compactMap { part -> String? in
            guard case let .page(stack, page) = part.part else { return nil }
            return stack.view(of: page).string
        }.joined()
    }

    @Test func aChangedPullRequestStatusLaysOutOnlyTheRepliesThatLinkToIt() {
        let layouts = ReplyLayouts()
        let linked = Self.reply("r1", "See https://github.com/acme/kelpie/pull/412.")
        let other = Self.reply("r2", "Nothing linked here.")
        let before = Self.context(pullRequestStatus: "Checks pending")
        let after = Self.context(pullRequestStatus: "Merged")
        let kept = layouts.layout(of: other, width: 500, context: before, isOpen: false)
        _ = layouts.layout(of: linked, width: 500, context: before, isOpen: false)

        #expect(layouts.forgetChanges(from: before, to: after) == ["r1"])
        #expect(layouts.layout(of: other, width: 500, context: after, isOpen: false) === kept)
        #expect(Self.text(of: layouts.layout(of: linked, width: 500, context: after, isOpen: false)).contains("Merged"))
    }

    private static func jira(_ status: String) -> ReplyContext {
        var context = ReplyContext()
        context.jiraSite = "acme.atlassian.net"
        context.jiraIssues = [JiraIssueKey("KEL-12")!: .init(summary: "Fix it", status: status, category: .inProgress, icon: nil)]
        return context
    }

    @Test func newDataForAJiraIssueLaysOutOnlyTheRepliesThatLinkToItOnTheSite() {
        let layouts = ReplyLayouts()
        let before = Self.jira("To Do")
        let after = Self.jira("In Review")
        for (id, text) in [("r1", "See https://acme.atlassian.net/browse/KEL-12"), ("r2", "See https://other.atlassian.net/browse/KEL-12")] {
            _ = layouts.layout(of: Self.reply(id, text), width: 500, context: before, isOpen: false)
        }

        #expect(layouts.forgetChanges(from: before, to: after) == ["r1"])
        #expect(Self.text(of: layouts.layout(of: Self.reply("r1", "See https://acme.atlassian.net/browse/KEL-12"), width: 500, context: after, isOpen: false))
            .contains("In Review"))
    }

    @Test func aReplyWithAKeyOfAProjectJiraLaterConfirmsIsLaidOutAgain() throws {
        let layouts = ReplyLayouts()
        let before = Self.jira("To Do")
        var after = before
        try after.jiraIssues[#require(JiraIssueKey("OPS-1"))] = .init(summary: "Other", status: "To Do", category: .toDo, icon: nil)
        _ = layouts.layout(of: Self.reply("r1", "Look at OPS-7 next."), width: 500, context: before, isOpen: false)
        _ = layouts.layout(of: Self.reply("r2", "Nothing here."), width: 500, context: before, isOpen: false)

        #expect(layouts.forgetChanges(from: before, to: after) == ["r1"])
    }

    @Test func aChangeToTheWorkersLaysOutEveryReply() {
        let layouts = ReplyLayouts()
        let before = Self.context(pullRequestStatus: "Merged")
        let after = Self.context(pullRequestStatus: "Merged", workerNeedsYou: true)
        let kept = layouts.layout(of: Self.reply("r2", "Nothing linked here."), width: 500, context: before, isOpen: false)

        #expect(layouts.forgetChanges(from: before, to: after) == nil)
        #expect(layouts.layout(of: Self.reply("r2", "Nothing linked here."), width: 500, context: after, isOpen: false) !== kept)
    }

    @Test func aRowThatOpensATurnStartsWithTheAgentsNameAndTime() {
        let layouts = ReplyLayouts()
        var context = ReplyContext()
        context.speaker = "Orchestrator"
        var opening = ConversationEntry(id: "r1", item: .reply("Done.", Date(timeIntervalSince1970: 1_795_168_800)), blocks: MarkdownBlocks.parse("Done."))
        opening.opensTurn = true
        var tools = ConversationEntry(id: "t1", item: .tools([ToolCall(name: "Bash", input: [:])]))
        tools.opensTurn = true

        let layout = layouts.layout(of: opening, width: 500, context: context, isOpen: false)
        let plain = layouts.layout(of: Self.reply("r2", "Done."), width: 500, context: context, isOpen: false)
        let toolLayout = layouts.layout(of: tools, width: 500, context: context, isOpen: false)

        #expect(Self.text(of: layout).hasPrefix("Orchestrator · "))
        #expect(Self.text(of: layout).hasSuffix("Done."))
        #expect(layout.height > plain.height)
        #expect(Self.text(of: toolLayout) == "Orchestrator")
        #expect(toolLayout.parts.last?.top ?? 0 > 0)
    }

    @Test func toolsShowTheSymbolsOfTheirKindsFoldedAndOneBeforeEachLineOpen() throws {
        let calls = ["Bash", "Read", "Bash", "Edit", "Grep"].map { ToolCall(name: $0, input: ["command": "make test"]) }

        let folded = ToolsBox(calls, isOpen: false, width: 500)
        let open = ToolsBox(calls, isOpen: true, width: 500)

        #expect(folded.symbols == ["terminal", "doc.text", "pencil"])
        let lines = try #require(open.lines)
        let text = try #require(lines.view(of: lines.pages[0]).textStorage)
        #expect((text.attribute(.replyChip, at: 0, effectiveRange: nil) as? ReplyChip)?.symbol == "terminal")
        #expect(text.string.hasPrefix("\u{202F}Bash  make test\n"))
    }

    @Test func aReplyPreparedInTheBackgroundReportsItsHeightAndIsKeptWhenNear() async {
        let layouts = ReplyLayouts()
        let text = "A reply.\n\n- with\n- a list"
        let entry = ConversationEntry(id: "r1", item: .reply(text, nil), blocks: MarkdownBlocks.parse(text))
        let height: CGFloat = await withCheckedContinuation { continuation in
            layouts.prepared = { _, height in
                continuation.resume(returning: height)
                return true
            }
            layouts.prepare(entry, width: 500, context: ReplyContext())
        }

        #expect(layouts.hasLayout(of: "r1", width: 500))
        #expect(layouts.layout(of: entry, width: 500, context: ReplyContext(), isOpen: false).height == height)
    }
}
