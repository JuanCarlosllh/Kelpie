import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// The list in a window that is never shown, with enough rows to scroll.
@MainActor
struct ConversationListViewTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 500), styleMask: [.borderless], backing: .buffered, defer: false)
    private let list = ConversationListView(model: WorkspaceModel(), session: ConversationSession(owner: .orchestrator), place: .orchestrator)

    init() {
        window.isReleasedWhenClosed = false
        list.frame = NSRect(x: 0, y: 0, width: 700, height: 500)
        window.contentView?.addSubview(list)
    }

    private static func entries(_ count: Int) -> [ConversationEntry] {
        (0 ..< count).flatMap { turn -> [ConversationEntry] in
            let reply = (0 ..< 6).map { "Paragraph \($0) of reply \(turn), long enough to wrap over more than a single line in a narrow list." }
                .joined(separator: "\n\n")
            return [
                ConversationEntry(id: "u\(turn)", item: .user("Question \(turn)", nil)),
                ConversationEntry(id: "t\(turn)", item: .tools([ToolCall(name: "Bash", input: ["command": "ls"]), ToolCall(name: "Read", input: [:])])),
                ConversationEntry(id: "r\(turn)", item: .reply(reply, nil), blocks: MarkdownBlocks.parse(reply)),
            ]
        }
    }

    private func show(_ entries: [ConversationEntry]) {
        list.show(entries, context: ReplyContext(), live: [:])
        list.layoutSubtreeIfNeeded()
    }

    private var distanceFromEnd: CGFloat {
        list.document.frame.height - list.clip.bounds.maxY
    }

    private func scroll(to top: CGFloat) {
        list.clip.scroll(to: NSPoint(x: 0, y: top))
        list.scrollView.reflectScrolledClipView(list.clip)
        list.layoutSubtreeIfNeeded()
    }

    @Test func aMessageOfTheUserStandsFurtherFromTheTurnBeforeIt() {
        show(Self.entries(2))

        func gap(_ index: Int) -> CGFloat {
            list.offsets[index] - list.offsets[index - 1] - list.heights[index - 1]
        }
        #expect(gap(1) == ConversationListView.spacing)
        #expect(gap(3) == ConversationListView.spacing + ConversationListView.turnGap)
    }

    @Test func itOpensAtItsEndAndBuildsOnlyTheRowsNearTheScreen() {
        show(Self.entries(60))

        #expect(list.document.frame.height > 5000)
        #expect(distanceFromEnd == 0)
        #expect(list.replyViews.count < 40)
        #expect(list.replyViews["r59"] != nil)
        #expect(list.replyViews["r0"] == nil)
    }

    @Test func aNewEntryKeepsTheEndInViewWhileTheListFollowsIt() {
        let entries = Self.entries(60)
        show(entries)

        show(entries + [ConversationEntry(id: "u60", item: .user("One more", nil))])

        #expect(distanceFromEnd == 0)
        #expect(list.replyViews["u60"] != nil)
        #expect(!list.hasNewBelow)
    }

    @Test func aRowTheUserReadsStaysPutWhenRowsAboveItGetTheirRealHeight() throws {
        show(Self.entries(60))
        let row = try #require(list.indexes["r30"])
        scroll(to: list.offsets[row] + 20)
        let before = list.clip.bounds.minY - list.offsets[row]

        for index in 0 ..< row { list.heightChanged(of: list.rows[index].entry.id, to: list.heights[index] + 37) }
        list.layoutSubtreeIfNeeded()

        #expect(abs(list.clip.bounds.minY - list.offsets[row] - before) < 0.5)
        #expect(distanceFromEnd > 100)
    }

    @Test func aNewEntryLeavesAScrolledListWhereItIsUntilAskedToFollow() throws {
        let entries = Self.entries(60)
        show(entries)
        let row = try #require(list.indexes["r30"])
        scroll(to: list.offsets[row])

        show(entries + [ConversationEntry(id: "u60", item: .user("One more", nil))])
        #expect(abs(list.clip.bounds.minY - list.offsets[row]) < 0.5)
        #expect(list.hasNewBelow)

        list.scrollToEnd()
        #expect(distanceFromEnd == 0)
        #expect(!list.hasNewBelow)
    }

    @Test func aReplyGrowingBelowAScrolledListIsNewUntilTheUserScrollsToTheEnd() throws {
        var entries = Self.entries(60)
        show(entries)
        let row = try #require(list.indexes["r30"])
        scroll(to: list.offsets[row])
        var reported: [Bool] = []
        list.newBelowChanged = { reported.append($0) }

        let longer = "Short at first, then a whole paragraph more while the orchestrator writes."
        entries[entries.count - 1] = ConversationEntry(id: "r59", item: .reply(longer, nil), blocks: MarkdownBlocks.parse(longer))
        show(entries)
        #expect(abs(list.clip.bounds.minY - list.offsets[row]) < 0.5)
        #expect(list.hasNewBelow)

        scroll(to: list.document.frame.height - list.clip.bounds.height)
        #expect(!list.hasNewBelow)
        #expect(reported == [true, false])
    }

    @Test func unfoldingToolsGrowsTheirRowAndKeepsItOpenAfterItScrollsAway() throws {
        show(Self.entries(60))
        let row = try #require(list.indexes["t59"])
        let folded = list.heights[row]

        list.toggleRow("t59")
        #expect(list.heights[row] > folded)
        let unfolded = list.heights[row]

        scroll(to: 0)
        #expect(list.replyViews["t59"] == nil)
        list.scrollToEnd()
        list.layoutSubtreeIfNeeded()
        #expect(list.heights[row] == unfolded)
        #expect(list.replyViews["t59"] != nil)
    }

    @Test func unfoldingALongCodeBlockGrowsItsReplyAndKeepsItOpenAfterItScrollsAway() throws {
        let code = (1 ... 45).map { "let value\($0) = \($0)" }.joined(separator: "\n")
        let reply = "Intro.\n\n```swift\n\(code)\n```"
        show(Self.entries(60) + [ConversationEntry(id: "code", item: .reply(reply, nil), blocks: MarkdownBlocks.parse(reply))])
        let row = try #require(list.indexes["code"])
        let folded = list.heights[row]

        list.toggleRow("code#1")
        #expect(list.heights[row] > folded)
        let unfolded = list.heights[row]

        scroll(to: 0)
        list.scrollToEnd()
        list.layoutSubtreeIfNeeded()
        #expect(list.heights[row] == unfolded)
    }

    @Test func aNarrowerListWrapsAgainAndStaysAtItsEnd() {
        show(Self.entries(20))
        let wide = list.document.frame.height

        list.setFrameSize(NSSize(width: 420, height: 500))
        list.layoutSubtreeIfNeeded()

        #expect(list.columnWidth == list.scrollView.contentSize.width - 2 * ConversationListView.gutter)
        #expect(list.document.frame.height != wide)
        #expect(distanceFromEnd == 0)
    }

    @Test func anEntryThatChangedIsMeasuredAgain() throws {
        var entries = Self.entries(20)
        show(entries)
        let row = try #require(list.indexes["r19"])
        let before = list.heights[row]

        entries[row] = ConversationEntry(id: "r19", item: .reply("Short.", nil), blocks: MarkdownBlocks.parse("Short."))
        show(entries)

        #expect(list.heights[row] < before)
        #expect(distanceFromEnd == 0)
    }
}
