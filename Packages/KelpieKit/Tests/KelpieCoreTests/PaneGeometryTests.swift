import CoreGraphics
@testable import KelpieCore
import Testing

struct PaneGeometryTests {
    private func pane(_ number: Int) -> PaneID {
        PaneID(rawValue: number)
    }

    private func leaf(_ number: Int) -> PaneNode {
        .pane(Pane(id: pane(number), tabs: [TerminalID(rawValue: number)], selected: TerminalID(rawValue: number)))
    }

    private func split(_ direction: SplitDirection, _ first: PaneNode, _ second: PaneNode, ratio: Double = 0.5) -> PaneNode {
        .split(direction, ratio: ratio, first: first, second: second)
    }

    private func ratio(of node: PaneNode?) -> Double? {
        if case let .split(_, ratio, _, _) = node { ratio } else { nil }
    }

    /// `[[1 / 2] | 3]`: a column of panes 1 and 2 on the left, pane 3 on the right.
    private var column: PaneNode {
        split(.right, split(.down, leaf(1), leaf(2)), leaf(3))
    }

    @Test func framesTileTheBoundsWithAOnePointGapAndOneDividerPerSplit() {
        let layout = PaneLayout(root: split(.right, leaf(1), split(.down, leaf(2), leaf(3))), focused: pane(1))

        let frames = layout.frames(in: CGRect(x: 0, y: 0, width: 201, height: 101), gap: 1)

        #expect(frames.panes == [
            pane(1): CGRect(x: 0, y: 0, width: 100, height: 101),
            pane(2): CGRect(x: 101, y: 0, width: 100, height: 50),
            pane(3): CGRect(x: 101, y: 51, width: 100, height: 50),
        ])
        #expect(frames.dividers == [
            SplitDivider(
                pane: pane(1),
                direction: .right,
                line: CGRect(x: 100, y: 0, width: 1, height: 101),
                container: CGRect(x: 0, y: 0, width: 201, height: 101),
            ),
            SplitDivider(
                pane: pane(2),
                direction: .down,
                line: CGRect(x: 101, y: 50, width: 100, height: 1),
                container: CGRect(x: 101, y: 0, width: 100, height: 101),
            ),
        ])
    }

    @Test func aDividerNamesAPaneThatTouchesItFromTheFirstSide() {
        let row = PaneLayout(root: split(.right, split(.right, leaf(1), leaf(2)), leaf(3)), focused: pane(1))
        let mixed = PaneLayout(root: column, focused: pane(1))
        let bounds = CGRect(x: 0, y: 0, width: 300, height: 300)

        #expect(row.frames(in: bounds).dividers.map(\.pane) == [pane(2), pane(1)])
        #expect(mixed.frames(in: bounds).dividers.map(\.pane) == [pane(1), pane(1)])
    }

    @Test func aZoomedPaneFillsTheBoundsAlone() throws {
        var layout = PaneLayout(root: column, focused: pane(2))
        try layout.toggleZoom(nil)
        let bounds = CGRect(x: 0, y: 0, width: 300, height: 200)

        let frames = layout.frames(in: bounds)

        #expect(frames.panes == [pane(2): bounds])
        #expect(frames.dividers.isEmpty)
    }

    @Test(arguments: [
        (CGPoint(x: 5, y: 50), Side?.some(.left)),
        (CGPoint(x: 95, y: 50), .right),
        (CGPoint(x: 50, y: 5), .up),
        (CGPoint(x: 50, y: 95), .down),
        (CGPoint(x: 20, y: 50), .left),
        (CGPoint(x: 10, y: 20), .left),
        (CGPoint(x: 50, y: 50), nil),
        (CGPoint(x: 25, y: 75), nil),
    ])
    func aDropNearAnEdgeSplitsAndADropInTheMiddleJoins(point: CGPoint, zone: Side?) {
        #expect(PaneLayout.dropZone(at: point, in: CGRect(x: 0, y: 0, width: 100, height: 100)) == zone)
    }

    @Test func anEmptyPaneRectHasNoDropZone() {
        #expect(PaneLayout.dropZone(at: .zero, in: CGRect(x: 0, y: 0, width: 0, height: 100)) == nil)
    }

    @Test(arguments: [
        (3, FocusTarget.side(.left), 1),
        (2, .side(.right), 3),
        (1, .side(.down), 2),
        (1, .side(.up), 1),
        (3, .side(.right), 3),
        (3, .next, 1),
        (1, .previous, 3),
        (1, .next, 2),
    ])
    func focusMovesToTheNearestPaneOnThatSideOrWrapsInOrder(start: Int, target: FocusTarget, end: Int) {
        var layout = PaneLayout(root: column, focused: pane(start))

        layout.focus(target)

        #expect(layout.focused == pane(end))
    }

    @Test func movingFocusToAnotherPaneEndsTheZoom() throws {
        var layout = PaneLayout(root: column, focused: pane(1))
        try layout.toggleZoom(nil)

        layout.focus(.side(.right))

        #expect(layout.zoomed == nil)
    }

    @Test(arguments: [(1, Side.right, 0.75), (2, .right, 0.75), (1, .left, 0.25), (2, .left, 0.25)])
    func resizingMovesTheDividerOnThatEdgeElseTheOppositeOne(from: Int, toward: Side, ratio: Double) throws {
        var layout = PaneLayout(root: split(.right, leaf(1), leaf(2)), focused: pane(1))

        try layout.resize(pane(from), toward: toward, points: 50, in: CGRect(x: 0, y: 0, width: 200 + PaneLayout.gap, height: 100))

        #expect(self.ratio(of: layout.root) == ratio)
    }

    @Test func resizingClampsTheRatioAndIgnoresTheOtherAxis() throws {
        var layout = PaneLayout(root: split(.right, leaf(1), leaf(2)), focused: pane(1))
        let bounds = CGRect(x: 0, y: 0, width: 200 + PaneLayout.gap, height: 100)

        try layout.resize(nil, toward: .down, points: 50, in: bounds)
        #expect(ratio(of: layout.root) == 0.5)
        try layout.resize(nil, toward: .right, points: 5000, in: bounds)
        #expect(ratio(of: layout.root) == 0.9)
    }

    @Test func anExactRatioSetsTheDividerOnThatEdgeOfThePane() throws {
        var layout = PaneLayout(root: split(.right, split(.right, leaf(1), leaf(2)), leaf(3)), focused: pane(1))

        try layout.resize(pane(2), toward: .right, ratio: 0.7)
        try layout.resize(pane(1), toward: .right, ratio: 0.3)

        #expect(layout.root == split(.right, split(.right, leaf(1), leaf(2), ratio: 0.3), leaf(3), ratio: 0.7))
    }

    @Test func anExactRatioNeedsADividerOnThatEdge() {
        var layout = PaneLayout(root: split(.right, leaf(1), leaf(2)), focused: pane(1))

        #expect(throws: CommandError.invalidArguments("pane 1 has no divider at its left")) {
            try layout.resize(pane(1), toward: .left, ratio: 0.3)
        }
    }

    @Test func panesSitNinePointsApartSoTheLineBetweenThemHasRoom() throws {
        let layout = PaneLayout(root: split(.right, leaf(1), leaf(2)), focused: pane(1))

        let frames = layout.frames(in: CGRect(x: 0, y: 0, width: 209, height: 100))

        #expect(PaneLayout.gap == 9)
        #expect(try #require(frames.panes[pane(2)]?.minX) - #require(frames.panes[pane(1)]?.maxX) == 9)
        #expect(frames.dividers.map(\.line) == [CGRect(x: 100, y: 0, width: 9, height: 100)])
    }

    @Test func aDividerDragKeepsTheDividerCentredUnderThePointer() {
        let across = SplitDivider(
            pane: pane(1),
            direction: .right,
            line: CGRect(x: 100, y: 0, width: 9, height: 101),
            container: CGRect(x: 0, y: 0, width: 209, height: 101),
        )
        let down = SplitDivider(
            pane: pane(2),
            direction: .down,
            line: CGRect(x: 0, y: 100, width: 100, height: 9),
            container: CGRect(x: 0, y: 0, width: 100, height: 209),
        )

        #expect(across.ratio(at: CGPoint(x: 104.5, y: 7)) == 0.5)
        #expect(across.ratio(at: CGPoint(x: 154.5, y: 7)) == 0.75)
        #expect(down.ratio(at: CGPoint(x: 400, y: 54.5)) == 0.25)
    }
}
