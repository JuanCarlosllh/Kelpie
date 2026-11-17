import AppKit
@testable import KelpieUI
import Testing
import WebKit

/// Zoom moves through fixed steps, as browsers do, and Actual Size returns to 100 %.
@MainActor
struct BrowserZoomTests {
    @Test func zoomMovesThroughTheStepsAndStopsAtTheEnds() {
        #expect(BrowserZoom.step(1, from: 1) == 1.1)
        #expect(BrowserZoom.step(-1, from: 1) == 0.9)
        #expect(BrowserZoom.step(1, from: 1.05) == 1.1)
        #expect(BrowserZoom.step(-1, from: 1.05) == 1)
        #expect(BrowserZoom.step(1, from: 3) == 3)
        #expect(BrowserZoom.step(-1, from: 0.5) == 0.5)
    }

    @Test func theTabZoomsItsPageAndActualSizeResetsIt() throws {
        let content = try #require(BrowserKind(store: .nonPersistent()).open("about:blank") {} as? BrowserContent)

        content.zoom(by: 1)
        content.zoom(by: 1)
        #expect(content.webView.pageZoom == 1.25)

        content.zoom(by: 0)
        #expect(content.webView.pageZoom == 1)
    }
}
