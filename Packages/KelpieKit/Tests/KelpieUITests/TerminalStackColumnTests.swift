import AppKit
import KelpieCore
@testable import KelpieUI
import Testing

/// The orchestrator's worker column sits at one edge of the stack, and a previewed worker's terminal shows inside it.
@MainActor
struct TerminalStackColumnTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
    private let stack = TerminalStack(model: WorkspaceModel(), slideDuration: 0)
    private let orchestrator = NSView()
    private let worker = NSView()

    init() {
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 500))
        window.contentView = content
        place(stack)
    }

    private func place(_ target: TerminalStack) {
        target.frame = CGRect(x: 0, y: 0, width: 900, height: 500)
        window.contentView?.addSubview(target)
        target.add(orchestrator)
        target.add(worker)
    }

    /// The slide waits only in a stack that slides, so the other tests see the settled layout at once.
    private func slidingStack(for duration: TimeInterval) -> TerminalStack {
        let sliding = TerminalStack(model: WorkspaceModel(), slideDuration: duration)
        place(sliding)
        return sliding
    }

    private func layout() throws -> PaneLayout {
        var layout = PaneLayout()
        try layout.open(TerminalID(rawValue: 1)) { PaneID(rawValue: 1) }
        return layout
    }

    private func show(_ column: TerminalStack.Column?, in target: TerminalStack? = nil) throws {
        try (target ?? stack).show(layout(), views: [TerminalID(rawValue: 1): orchestrator], takesFocus: false, column: column, strips: false)
    }

    private func list(_ placement: WorkerPlacement = .left, width: Double? = 300) -> TerminalStack.Column {
        TerminalStack.Column(placement: placement, width: width)
    }

    private func preview(_ surface: NSView?, _ placement: WorkerPlacement = .left, prompt: AgentPrompt? = nil) -> TerminalStack.Column {
        TerminalStack.Column(placement: placement, width: 300, preview: TerminalStack.Guest(surface: surface, prompt: prompt))
    }

    private var edge: ColumnEdgeView? {
        stack.subviews.lazy.compactMap { $0 as? ColumnEdgeView }.first
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 250 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    @Test func theListTakesItsWidthAtItsEdgeAndThePanesTakeTheRest() throws {
        try show(list(.left))
        #expect(orchestrator.frame == CGRect(x: 300, y: 0, width: 600, height: 500))

        try show(list(.right))
        #expect(orchestrator.frame == CGRect(x: 0, y: 0, width: 600, height: 500))
    }

    /// The resize edge owns a strip of its own, so the terminal's text pointer never competes with the resize pointer.
    @Test func aWorkerOnItsTerminalTabShowsInsideTheColumnBelowTheHeader() throws {
        try show(preview(worker, .left))
        #expect(worker.frame == CGRect(x: 0, y: 98, width: 294, height: 402))
        #expect(!worker.isHidden)
        #expect(orchestrator.frame == CGRect(x: 300, y: 0, width: 600, height: 500))

        try show(preview(worker, .right))
        #expect(worker.frame == CGRect(x: 606, y: 98, width: 294, height: 402))
        #expect(orchestrator.frame == CGRect(x: 0, y: 0, width: 600, height: 500))
    }

    /// Settings moves the column while it shows, with no new layout from the window.
    @Test func aNewPlacementMovesTheShownColumnToTheOtherEdge() throws {
        try show(preview(worker, .left))

        stack.place(.right)

        #expect(orchestrator.frame == CGRect(x: 0, y: 0, width: 600, height: 500))
        #expect(worker.frame == CGRect(x: 606, y: 98, width: 294, height: 402))
    }

    /// As the sidebar's divider does, the edge points only the way the column can still go.
    @Test func theEdgePointsOnlyWhereTheColumnCanGo() throws {
        try show(list(.left, width: 260))
        #expect(edge?.directions == .right)
        try show(list(.left, width: 520))
        #expect(edge?.directions == .left)
        try show(list(.left, width: 300))
        #expect(edge?.directions == [.left, .right])
        try show(list(.right, width: 260))
        #expect(edge?.directions == .left)
        try show(list(.right, width: 520))
        #expect(edge?.directions == .right)
    }

    @Test func anEdgeThatTheRoomStopsCannotGrow() throws {
        stack.frame = CGRect(x: 0, y: 0, width: 600, height: 500)

        try show(list(width: 500))

        #expect(edge?.directions == [.left])
    }

    @Test func anActivityPreviewPlacesNoTerminalAndLeavesThePanesAlone() throws {
        try show(preview(worker))

        try show(preview(nil))

        #expect(worker.isHidden)
        #expect(orchestrator.frame == CGRect(x: 300, y: 0, width: 600, height: 500))
    }

    @Test func aQuestionCardSitsAboveTheTerminalAndLeavesItAtLeastHalf() throws {
        let question = AgentPrompt(terminal: TerminalID(rawValue: 2), detail: AgentDetail(question: "Which branch?"), asker: .worker)

        try show(preview(worker, prompt: question))

        #expect(worker.frame.minY > 98)
        #expect(worker.frame.maxY == 500)
        #expect(worker.frame.height >= 201)
    }

    @Test func aSavedWidthStaysWithinTheColumnsRange() throws {
        try show(list(width: 100))
        #expect(orchestrator.frame.minX == 260)

        try show(list(width: 800))
        #expect(orchestrator.frame.minX == 520)

        try show(list(width: nil))
        #expect(orchestrator.frame.minX == 320)
    }

    @Test func aNarrowStackShrinksTheColumnBeforeThePanes() throws {
        stack.frame = CGRect(x: 0, y: 0, width: 600, height: 500)

        try show(list(width: 500))

        #expect(orchestrator.frame == CGRect(x: 360, y: 0, width: 240, height: 500))
    }

    /// The surface is a sibling of the column, so it would draw over the conversation if it slid with the preview.
    @Test(.enabled(if: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion))
    func aTerminalOpenedFromTheListWaitsForTheSlide() async throws {
        let sliding = slidingStack(for: 0.05)
        try show(list(), in: sliding)

        try show(preview(worker), in: sliding)
        #expect(worker.isHidden)

        #expect(await eventually { !worker.isHidden })
        #expect(worker.frame == CGRect(x: 0, y: 98, width: 294, height: 402))
    }

    @Test func goingBackHidesTheTerminalAtOnce() throws {
        let sliding = slidingStack(for: 10)
        try show(preview(worker), in: sliding)
        #expect(!worker.isHidden)

        try show(list(), in: sliding)

        #expect(worker.isHidden)
    }

    @Test func aPreviewShowsAtOnceWhenTheColumnComesBack() throws {
        let sliding = slidingStack(for: 10)
        try show(nil, in: sliding)

        try show(preview(worker), in: sliding)

        #expect(!worker.isHidden)
    }

    @Test func anotherTabOfTheShownPreviewShowsItsTerminalWithoutWaiting() throws {
        let sliding = slidingStack(for: 10)
        try show(preview(nil), in: sliding)

        try show(preview(worker), in: sliding)

        #expect(!worker.isHidden)
    }

    @Test func withoutAColumnThePanesTakeTheWholeStack() throws {
        try show(preview(worker))

        try show(nil)

        #expect(orchestrator.frame == CGRect(x: 0, y: 0, width: 900, height: 500))
        #expect(worker.isHidden)
    }
}
