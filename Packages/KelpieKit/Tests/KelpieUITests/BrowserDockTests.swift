import AppKit
@testable import KelpieUI
import Testing
import WebKit

/// The docked inspector is private WebKit API inside our own view, so these pin what the browser tab relies on.
@MainActor
struct BrowserDockTests {
    private let server: LoopbackServer
    private let window: NSWindow
    private let dock: InspectorDock

    init() async throws {
        server = try await LoopbackServer(routes: ["/": .init(body: "<title>Dock</title><p>hello</p>")])
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        WebInspector.enableDeveloperExtras(in: configuration.preferences)
        dock = InspectorDock(webView: WKWebView(frame: .zero, configuration: configuration))
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        dock.frame = window.contentView!.bounds
        dock.autoresizingMask = [.width, .height]
        window.contentView!.addSubview(dock)
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 250 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    @Test func everyPrivateSelectorTheInspectorSendsExists() {
        #expect(WebInspector(webView: dock.webView).isAvailable)
        #expect(WKPreferences().responds(to: NSSelectorFromString("_setDeveloperExtrasEnabled:")))
    }

    @Test func theInspectorDocksBesideThePageAndFollowsTheDock() async throws {
        let wasActive = NSApp?.isActive
        dock.webView.load(URLRequest(url: server.url("/")))
        #expect(await eventually { dock.webView.title == "Dock" })
        let inspector = WebInspector(webView: dock.webView)

        inspector.show()
        #expect(await eventually { inspector.isVisible })
        inspector.attach()

        #expect(await eventually { dock.dockedInspector != nil })
        let docked = try #require(dock.dockedInspector)
        #expect(await eventually { fills(dock, with: docked) })

        window.setContentSize(NSSize(width: 1100, height: 800))
        #expect(await eventually { fills(dock, with: docked) })

        dock.isHidden = true
        dock.isHidden = false
        #expect(dock.dockedInspector === docked)
        #expect(NSApp?.isActive == wasActive)
        inspector.close()
        server.stop()
    }

    private func fills(_ dock: InspectorDock, with docked: NSView) -> Bool {
        let page = dock.webView.frame, tools = docked.frame
        let covered = page.width * page.height + tools.width * tools.height
        return !page.intersects(tools) && abs(covered - dock.bounds.width * dock.bounds.height) < 2 && tools.height > 0
    }
}

extension BrowserDockTests {
    private func tiles() -> Bool {
        guard let docked = dock.dockedInspector else { return false }
        let page = dock.webView.frame, tools = docked.frame
        let inside = dock.bounds.insetBy(dx: -0.5, dy: -0.5)
        let overlap = page.intersection(tools)
        let covered = page.width * page.height + tools.width * tools.height
        return inside.contains(page) && inside.contains(tools) && (overlap.isNull || overlap.width * overlap.height < 1)
            && abs(covered - dock.bounds.width * dock.bounds.height) < dock.bounds.width + dock.bounds.height
    }

    private func dockInspector() async -> WebInspector {
        dock.webView.load(URLRequest(url: server.url("/")))
        _ = await eventually { dock.webView.title == "Dock" }
        let inspector = WebInspector(webView: dock.webView)
        inspector.show()
        inspector.attach()
        _ = await eventually { dock.dockedInspector != nil }
        return inspector
    }

    // Catches: a grow after a shrink that keeps the page and the inspector apart
    @Test func thePageAndTheInspectorTileTheDockWhenTheWindowGrowsAgainAfterShrinking() async {
        let inspector = await dockInspector()
        window.setContentSize(NSSize(width: 600, height: 400))
        _ = await eventually { tiles() }

        window.setContentSize(NSSize(width: 1100, height: 800))

        #expect(await eventually { tiles() }, "dock \(dock.bounds) page \(dock.webView.frame) tools \(String(describing: dock.dockedInspector?.frame))")
        inspector.close()
        server.stop()
    }

    // Catches: closing the inspector leaving the page at its shrunken size or the inspector view behind
    @Test func thePageFillsTheDockAgainWhenTheInspectorCloses() async {
        let inspector = await dockInspector()

        inspector.close()

        #expect(await eventually { dock.dockedInspector == nil && dock.webView.frame == dock.bounds })
        #expect(!inspector.isVisible)
        server.stop()
    }

    // Catches: reopening that stays detached or docks a second inspector view
    @Test func theInspectorDocksAgainAfterBeingClosedAndShownTwice() async {
        let inspector = await dockInspector()
        inspector.close()
        #expect(await eventually { dock.dockedInspector == nil })

        inspector.show()
        inspector.attach()
        inspector.show()
        inspector.attach()

        #expect(await eventually { dock.dockedInspector != nil && tiles() })
        #expect(dock.subviews.count == 2)
        inspector.close()
        server.stop()
    }

    // Catches: close or attach on an inspector that was never shown crashing or resizing the page
    @Test func closingAnInspectorThatWasNeverShownChangesNothing() {
        let inspector = WebInspector(webView: dock.webView)

        inspector.close()
        inspector.attach()

        #expect(!inspector.isVisible)
        #expect(dock.webView.frame == dock.bounds)
        #expect(dock.subviews.count == 1)
        server.stop()
    }

    // Catches: a macOS without the private selector crashing instead of reporting the inspector unavailable
    @Test func aWebViewWithoutTheInspectorSelectorIsUnavailableNotFatal() {
        final class Plain: WKWebView {
            override func responds(to selector: Selector!) -> Bool {
                selector == NSSelectorFromString("_inspector") ? false : super.responds(to: selector)
            }
        }
        let inspector = WebInspector(webView: Plain(frame: .zero, configuration: WKWebViewConfiguration()))

        #expect(!inspector.isAvailable)
        #expect(!inspector.isVisible)
        inspector.show()
        inspector.attach()
        inspector.close()
        server.stop()
    }
}
