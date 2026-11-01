import AppKit
@testable import KelpieUI
import Testing

/// HIToolbox sets itself up lazily and not thread-safely, so parallel `NSEvent(cgEvent:)` calls corrupted the heap.
@MainActor
struct HistoryStepTests {
    private static func button(_ number: UInt32) throws -> Int {
        let mouseButton = try #require(CGMouseButton(rawValue: number))
        let cgEvent = try #require(CGEvent(mouseEventSource: nil, mouseType: .otherMouseDown, mouseCursorPosition: .zero, mouseButton: mouseButton))
        return try #require(NSEvent(cgEvent: cgEvent)).buttonNumber
    }

    /// The middle button closes tabs, so only the side buttons are history steps.
    @Test(arguments: [(2, nil), (3, HistoryStep.back), (4, .forward), (5, nil)] as [(UInt32, HistoryStep?)])
    func onlyTheSideButtonsAreHistorySteps(button: UInt32, step: HistoryStep?) throws {
        #expect(try HistoryStep(sideButton: Self.button(button)) == step)
    }
}
