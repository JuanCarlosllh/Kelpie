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

    @Test func codeGetsAHeaderAndATableNone() {
        let code = ReplyBox(Self.text(lines: 2), title: "swift")
        let table = ReplyBox(Self.text(lines: 2), title: nil)

        #expect(code.height == table.height + ReplyStyle.boxHeader + 1)
        #expect(code.copied == "line 0\nline 1")
    }

    @Test func aBubbleHugsItsTextAtTheTrailingEdge() {
        let short = BubbleBox("Hello", width: 600)
        let long = BubbleBox(String(repeating: "word ", count: 200), width: 600)

        #expect(short.frame.maxX == 600)
        #expect(short.frame.width < 100)
        #expect(long.frame.minX >= BubbleBox.lead && long.frame.minX < BubbleBox.lead + 40)
        #expect(long.frame.height > short.frame.height)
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
