@testable import KelpieCore
import Testing

struct PaneLayoutTests {
    private final class PaneCounter {
        private var last = 0

        func next() -> PaneID {
            last += 1
            return PaneID(rawValue: last)
        }
    }

    private let panes = PaneCounter()

    private func terminal(_ number: Int) -> TerminalID {
        TerminalID(rawValue: number)
    }

    private func pane(_ number: Int) -> PaneID {
        PaneID(rawValue: number)
    }

    private func leaf(_ id: Int, _ tabs: [Int], selected: Int? = nil) -> PaneNode {
        .pane(Pane(id: pane(id), tabs: tabs.map(terminal), selected: terminal(selected ?? tabs.last!)))
    }

    private func layout(_ tabs: Int...) -> PaneLayout {
        var layout = PaneLayout()
        for number in tabs {
            try? layout.open(terminal(number), newPane: panes.next)
        }
        return layout
    }

    /// Pane 1 on the left with terminal 1, pane 2 on the right with terminal 2.
    private func sideBySide() throws -> PaneLayout {
        var layout = layout(1)
        try layout.split(pane(1), side: .right, with: terminal(2), newPane: panes.next)
        return layout
    }

    @Test func theFirstTerminalMakesOneFocusedPaneAndLaterTerminalsJoinTheFocusedPane() {
        let layout = layout(1, 2)

        #expect(layout.root == leaf(1, [1, 2]))
        #expect(layout.focused == pane(1))
        #expect(layout.focusedTerminal == terminal(2))
    }

    @Test func openingInAnotherPaneFocusesItAndAnUnknownPaneFails() throws {
        var layout = try sideBySide()

        try layout.open(terminal(3), in: pane(1), newPane: panes.next)

        #expect(layout.pane(pane(1))?.tabs == [terminal(1), terminal(3)])
        #expect(layout.focusedTerminal == terminal(3))
        #expect(throws: CommandError.invalidArguments("no pane 9")) {
            try layout.open(terminal(4), in: pane(9), newPane: panes.next)
        }
    }

    @Test(arguments: [
        (Side.right, SplitDirection.right, false),
        (.down, .down, false),
        (.left, .right, true),
        (.up, .down, true),
    ])
    func aSplitPutsTheNewPaneOnItsSideWithHalfTheSpace(side: Side, direction: SplitDirection, newFirst: Bool) throws {
        var layout = layout(1)

        try layout.split(pane(1), side: side, with: terminal(2), newPane: panes.next)

        let old = leaf(1, [1]), new = leaf(2, [2])
        #expect(layout.root == .split(direction, ratio: 0.5, first: newFirst ? new : old, second: newFirst ? old : new))
        #expect(layout.focused == pane(2))
    }

    @Test func splittingAnEmptyLayoutOpensItsFirstPane() throws {
        var layout = PaneLayout()

        try layout.split(nil, side: .right, with: terminal(1), newPane: panes.next)

        #expect(layout.root == leaf(1, [1]))
    }

    @Test func aSplitWithATerminalFromAnotherPaneMovesItThereAndCollapsesTheEmptiedPane() throws {
        var layout = try sideBySide()

        try layout.split(pane(1), side: .down, with: terminal(2), newPane: panes.next)

        #expect(layout.root == .split(.down, ratio: 0.5, first: leaf(1, [1]), second: leaf(3, [2])))
        #expect(layout.focused == pane(3))
    }

    @Test func aPaneCannotBeSplitWithItsOnlyTab() {
        var layout = layout(1)

        #expect(throws: CommandError.invalidArguments("terminal 1 is the only tab of pane 1")) {
            try layout.split(pane(1), side: .right, with: terminal(1), newPane: panes.next)
        }
    }

    @Test func aPaneWithSeveralTabsCanBeSplitWithOneOfThem() throws {
        var layout = layout(1, 2)

        try layout.split(pane(1), side: .right, with: terminal(1), newPane: panes.next)

        #expect(layout.root == .split(.right, ratio: 0.5, first: leaf(1, [2]), second: leaf(2, [1])))
    }

    @Test func aMoveToAnotherPaneUsesTheIndexAndAppendsByDefault() throws {
        var layout = layout(1, 3)
        try layout.split(pane(1), side: .right, with: terminal(2), newPane: panes.next)
        try layout.open(terminal(4), in: pane(2), newPane: panes.next)

        try layout.move(terminal(3), to: pane(2), index: 1)
        try layout.move(terminal(1), to: pane(2), index: nil)

        #expect(layout.root == leaf(2, [2, 3, 4, 1], selected: 1))
        #expect(layout.focused == pane(2))
    }

    @Test(arguments: [(0, [3, 1, 2]), (1, [1, 3, 2]), (2, [1, 2, 3]), (9, [1, 2, 3])])
    func aMoveInsideAPaneReordersWithTheIndexCountedWithoutTheMovedTab(index: Int, order: [Int]) throws {
        var layout = layout(1, 2, 3)

        try layout.move(terminal(3), to: pane(1), index: index)

        #expect(layout.root == leaf(1, order, selected: 3))
    }

    @Test func aMoveOfAnUnknownTerminalOrToAnUnknownPaneFails() {
        var layout = layout(1)

        #expect(throws: CommandError.invalidArguments("no terminal 9")) { try layout.move(terminal(9), to: pane(1), index: nil) }
        #expect(throws: CommandError.invalidArguments("no pane 9")) { try layout.move(terminal(1), to: pane(9), index: nil) }
    }

    @Test func closingTheSelectedTabSelectsTheRightNeighbourThenTheLeft() throws {
        var layout = layout(1, 2, 3)
        try layout.select(terminal(2))

        layout.remove(terminal(2))
        #expect(layout.focusedTerminal == terminal(3))
        layout.remove(terminal(3))
        #expect(layout.focusedTerminal == terminal(1))
        layout.remove(terminal(1))
        #expect(layout.root == nil)
        #expect(layout.focused == nil)
    }

    @Test func closingTheLastTabOfAFirstPaneGivesItsPlaceToTheSiblingAndFocusesItsFirstLeaf() throws {
        var layout = try sideBySide()
        try layout.split(pane(2), side: .down, with: terminal(3), newPane: panes.next)
        try layout.select(terminal(1))

        layout.remove(terminal(1))

        #expect(layout.root == .split(.down, ratio: 0.5, first: leaf(2, [2]), second: leaf(3, [3])))
        #expect(layout.focused == pane(2))
    }

    @Test func closingTheLastTabOfASecondPaneFocusesTheLastLeafOfItsSibling() throws {
        var layout = layout(1)
        try layout.split(pane(1), side: .right, with: terminal(3), newPane: panes.next)
        try layout.split(pane(1), side: .down, with: terminal(2), newPane: panes.next)
        try layout.select(terminal(3))

        layout.remove(terminal(3))

        #expect(layout.root == .split(.down, ratio: 0.5, first: leaf(1, [1]), second: leaf(3, [2])))
        #expect(layout.focused == pane(3))
    }

    @Test func closingAPaneThatIsNotFocusedKeepsTheFocus() throws {
        var layout = try sideBySide()

        layout.remove(terminal(1))

        #expect(layout.root == leaf(2, [2]))
        #expect(layout.focused == pane(2))
    }

    @Test func selectingATerminalSelectsItsTabAndFocusesItsPane() throws {
        var layout = layout(1, 2)
        try layout.split(pane(1), side: .right, with: terminal(3), newPane: panes.next)

        try layout.select(terminal(1))

        #expect(layout.focused == pane(1))
        #expect(layout.focusedTerminal == terminal(1))
        #expect(throws: CommandError.invalidArguments("no terminal 9")) { try layout.select(terminal(9)) }
    }

    @Test func tabCyclingWrapsInsideTheFocusedPane() {
        var layout = layout(1, 2, 3)

        layout.selectTab(offset: 1)
        #expect(layout.focusedTerminal == terminal(1))
        layout.selectTab(offset: -1)
        #expect(layout.focusedTerminal == terminal(3))
    }

    @Test func zoomNeedsASplit() throws {
        var layout = layout(1)

        try layout.toggleZoom(nil)

        #expect(layout.zoomed == nil)
    }

    @Test func zoomSurvivesOnlyTabChangesInTheZoomedPane() throws {
        var layout = try sideBySide()
        try layout.open(terminal(3), newPane: panes.next)
        try layout.select(terminal(1))
        try layout.toggleZoom(pane(2))
        #expect(layout.zoomed == pane(2))
        #expect(layout.focused == pane(2))

        layout.selectTab(offset: 1)
        #expect(layout.zoomed == pane(2))
        try layout.select(terminal(1))
        #expect(layout.zoomed == nil)

        try layout.toggleZoom(nil)
        try layout.split(nil, side: .down, with: terminal(4), newPane: panes.next)
        #expect(layout.zoomed == nil)

        try layout.toggleZoom(nil)
        try layout.toggleZoom(nil)
        #expect(layout.zoomed == nil)
    }

    @Test func closingTheZoomedPaneOrTheLastSplitEndsTheZoom() throws {
        var layout = try sideBySide()
        try layout.toggleZoom(pane(2))

        layout.remove(terminal(1))

        #expect(layout.zoomed == nil)
    }

    @Test func equalizeWeighsEachSideByItsPanesAlongTheSameAxis() throws {
        var row = layout(1)
        try row.split(pane(1), side: .right, with: terminal(2), newPane: panes.next)
        try row.split(pane(2), side: .right, with: terminal(3), newPane: panes.next)
        try row.split(pane(3), side: .down, with: terminal(4), newPane: panes.next)

        row.equalize()

        let column = PaneNode.split(.down, ratio: 0.5, first: leaf(3, [3]), second: leaf(4, [4]))
        let inner = PaneNode.split(.right, ratio: 0.5, first: leaf(2, [2]), second: column)
        #expect(row.root == .split(.right, ratio: 1.0 / 3.0, first: leaf(1, [1]), second: inner))
    }
}
