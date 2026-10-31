import KelpieCore
@testable import KelpieUI
import Testing

struct CardHoverTests {
    private let start = ContinuousClock.now
    private let feature = Space.worktree("/w/app/feature")
    private let base = Space.project(ProjectID(rawValue: 1))

    private func at(_ milliseconds: Int) -> ContinuousClock.Instant {
        start + .milliseconds(milliseconds)
    }

    private func shown(_ space: Space) -> CardHover {
        var hover = CardHover()
        hover.enter(glyph: space, at: at(0))
        _ = hover.settle(at: at(250))
        return hover
    }

    @Test func aCardShowsOnceThePointerRestsOnAGlyph() {
        var hover = CardHover()
        hover.enter(glyph: feature, at: at(0))

        #expect(hover.settle(at: at(249)) == at(250))
        #expect(hover.shown == nil)
        #expect(hover.settle(at: at(250)) == nil)
        #expect(hover.shown == feature)
    }

    /// Moving the mouse through the sidebar must never pop cards over the terminal.
    @Test func aPointerPassingOverAGlyphShowsNothing() {
        var hover = CardHover()
        hover.enter(glyph: feature, at: at(0))
        hover.leave(at: at(100))

        _ = hover.settle(at: at(250))
        _ = hover.settle(at: at(400))

        #expect(hover.shown == nil)
    }

    @Test func leavingTheGlyphHidesTheCardAfterAGrace() {
        var hover = shown(feature)
        hover.leave(at: at(300))

        #expect(hover.settle(at: at(449)) == at(450))
        #expect(hover.shown == feature)
        #expect(hover.settle(at: at(450)) == nil)
        #expect(hover.shown == nil)
    }

    /// The card sits beside the glyph, so the pointer crosses a gap on its way to the title link.
    @Test func movingIntoTheCardWithinTheGraceKeepsIt() {
        var hover = shown(feature)
        hover.leave(at: at(300))
        hover.enterCard()

        #expect(hover.settle(at: at(1000)) == nil)
        #expect(hover.shown == feature)
    }

    @Test func leavingTheCardHidesItAfterTheGrace() {
        var hover = shown(feature)
        hover.enterCard()
        hover.leave(at: at(500))

        _ = hover.settle(at: at(650))

        #expect(hover.shown == nil)
    }

    @Test func anotherGlyphTakesOverAtOnceWhileACardShows() {
        var hover = shown(feature)
        hover.leave(at: at(300))
        hover.enter(glyph: base, at: at(310))

        #expect(hover.settle(at: at(310)) == nil)
        #expect(hover.shown == base)
    }

    @Test func toggleShowsAPinnedCardThatIgnoresThePointerLeaving() {
        var hover = CardHover()
        hover.toggle(feature)
        hover.leave(at: at(0))

        #expect(hover.settle(at: at(1000)) == nil)
        #expect(hover.shown == feature)
        #expect(hover.isPinned)
    }

    @Test func aSecondToggleOfTheSameSpaceHidesTheCard() {
        var hover = CardHover()
        hover.toggle(feature)
        hover.toggle(feature)

        #expect(hover.shown == nil)
        #expect(!hover.isPinned)
    }

    @Test func toggleOfAnotherSpaceMovesThePinnedCard() {
        var hover = CardHover()
        hover.toggle(feature)
        hover.toggle(base)

        #expect(hover.shown == base)
        #expect(hover.isPinned)
    }

    @Test func aGlyphHoverTurnsAPinnedCardBackIntoAHoverCard() {
        var hover = CardHover()
        hover.toggle(feature)
        hover.enter(glyph: feature, at: at(0))
        _ = hover.settle(at: at(0))
        hover.leave(at: at(10))

        _ = hover.settle(at: at(160))

        #expect(hover.shown == nil)
    }

    @Test func dismissClearsEverything() {
        var hover = shown(feature)
        hover.leave(at: at(300))
        hover.dismiss()

        #expect(hover.shown == nil)
        #expect(hover.settle(at: at(1000)) == nil)
    }
}
