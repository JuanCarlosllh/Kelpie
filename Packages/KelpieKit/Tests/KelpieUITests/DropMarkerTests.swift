@testable import KelpieUI
import Testing

struct DropMarkerTests {
    @Test func aDragOverTheTargetShowsTheSlotUnderThePointer() {
        var marker = DropMarker()
        marker.enter()
        marker.move(to: 2)

        #expect(marker.slot == 2)
    }

    @Test func anUpdateThatSwiftUISendsAfterTheDropLeavesNoMarker() {
        var marker = DropMarker()
        marker.enter()
        marker.move(to: 1)
        marker.drop()
        marker.move(to: 1)

        #expect(marker.slot == nil)
    }

    @Test func theNextDragShowsTheMarkerAgain() {
        var marker = DropMarker()
        marker.enter()
        marker.drop()
        marker.enter()
        marker.move(to: 0)

        #expect(marker.slot == 0)
    }

    @Test func aDragThatLeavesTheTargetLeavesNoMarker() {
        var marker = DropMarker()
        marker.enter()
        marker.move(to: 3)
        marker.exit()

        #expect(marker.slot == nil)
    }
}
