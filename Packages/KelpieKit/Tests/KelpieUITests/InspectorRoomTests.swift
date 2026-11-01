import CoreGraphics
@testable import KelpieUI
import Testing

struct InspectorRoomTests {
    private static let screen = CGRect(x: 0, y: 25, width: 1440, height: 875)

    @Test func aWideEnoughWindowKeepsItsFrame() {
        let window = CGRect(x: 100, y: 100, width: 1100, height: 720)

        let room = InspectorRoom(window: window, screen: Self.screen, sidebar: 280, inspector: 280)

        #expect(room == InspectorRoom(frame: window, hidesSidebar: false))
    }

    @Test func aNarrowWindowGrowsToTheRightJustEnough() {
        let room = InspectorRoom(window: CGRect(x: 300, y: 200, width: 720, height: 600), screen: Self.screen, sidebar: 280, inspector: 280)

        #expect(room == InspectorRoom(frame: CGRect(x: 300, y: 200, width: 840, height: 600), hidesSidebar: false))
    }

    @Test func aWindowAtTheRightEdgeGrowsToTheLeftInstead() {
        let room = InspectorRoom(window: CGRect(x: 700, y: 200, width: 720, height: 600), screen: Self.screen, sidebar: 280, inspector: 280)

        #expect(room.frame == CGRect(x: 600, y: 200, width: 840, height: 600))
    }

    @Test func aHiddenSidebarNeedsNoRoom() {
        let window = CGRect(x: 300, y: 200, width: 720, height: 600)

        #expect(InspectorRoom(window: window, screen: Self.screen, sidebar: nil, inspector: 280).frame == window)
    }

    @Test func aScreenTooNarrowForAllThreeHidesTheSidebar() {
        let small = CGRect(x: 0, y: 0, width: 800, height: 600)
        let window = CGRect(x: 40, y: 0, width: 720, height: 600)

        #expect(InspectorRoom(window: window, screen: small, sidebar: 400, inspector: 280) == InspectorRoom(frame: window, hidesSidebar: true))
    }

    @Test func aWindowNeverGrowsPastTheScreen() {
        let small = CGRect(x: 0, y: 0, width: 760, height: 600)

        let room = InspectorRoom(window: CGRect(x: 20, y: 0, width: 720, height: 600), screen: small, sidebar: nil, inspector: 400)

        #expect(room.frame == CGRect(x: 0, y: 0, width: 760, height: 600))
    }
}
