import Foundation
import KelpieCore
@testable import KelpieUI
import Testing

struct TerminalDragTests {
    private let three = TerminalID(rawValue: 3)

    @Test func aPayloadFromThisProcessNamesItsTerminal() {
        let data = TerminalDrag(terminal: three, pid: 100).data

        #expect(TerminalDrag.terminal(in: data, pid: 100) == three)
    }

    @Test func aPayloadFromAnotherKelpieOrGarbageMovesNothing() {
        #expect(TerminalDrag.terminal(in: TerminalDrag(terminal: three, pid: 200).data, pid: 100) == nil)
        #expect(TerminalDrag.terminal(in: Data("3".utf8), pid: 100) == nil)
        #expect(TerminalDrag.terminal(in: nil, pid: 100) == nil)
    }

    @Test(arguments: [
        ([1, 2, 3], 1, 3, 2),
        ([1, 2, 3], 3, 0, 0),
        ([1, 2, 3], 2, 2, 1),
        ([1, 2, 3], 9, 1, 1),
    ])
    func aDropSlotBecomesAnIndexCountedWithoutTheDraggedTab(tabs: [Int], dragged: Int, slot: Int, index: Int) {
        let ids = tabs.map { TerminalID(rawValue: $0) }

        #expect(TerminalDrag.index(slot: slot, dragging: TerminalID(rawValue: dragged), in: ids) == index)
    }
}
