import CoreGraphics
@testable import KelpieUI
import Testing

/// AppKit screen coordinates, with y going up.
struct CardPlacementTests {
    private let screen = CGRect(x: 0, y: 25, width: 1440, height: 850)
    private let size = CGSize(width: 320, height: 180)

    private func glyph(left: CGFloat = 220, bottom: CGFloat = 600) -> CGRect {
        CGRect(x: left, y: bottom, width: 14, height: 14)
    }

    @Test func theCardSitsRightOfTheGlyphWithItsTopJustAbove() {
        #expect(CardPlacement.frame(of: size, beside: glyph(), within: screen) == CGRect(x: 242, y: 446, width: 320, height: 180))
    }

    @Test func aCardThatWouldLeaveTheBottomMovesUp() {
        #expect(CardPlacement.frame(of: size, beside: glyph(bottom: 40), within: screen).minY == 25)
    }

    @Test func aCardThatWouldLeaveTheTopMovesDown() {
        #expect(CardPlacement.frame(of: size, beside: glyph(bottom: 870), within: screen).maxY == 875)
    }

    @Test func aCardThatWouldLeaveTheRightEdgeFlipsLeftOfTheGlyph() {
        #expect(CardPlacement.frame(of: size, beside: glyph(left: 1400), within: screen).maxX == 1392)
    }
}
