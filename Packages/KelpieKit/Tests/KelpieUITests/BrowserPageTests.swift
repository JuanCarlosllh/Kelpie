import AppKit
import KelpieCore
@testable import KelpieUI
import Testing
import WebKit

/// The keys go where the user expects: into the page when the tab shows, into the URL field on ⌘L, and back on Escape.
@MainActor
struct BrowserPageTests {
    private let window: NSWindow
    private let content: BrowserContent
    private var runs: [(String, [String: String])] {
        recorder.runs
    }

    private let recorder = Recorder()

    @MainActor
    final class Recorder {
        var runs: [(String, [String: String])] = []
    }

    init() throws {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        content = try #require(BrowserKind(store: .nonPersistent()).open("http://127.0.0.1:9/") {} as? BrowserContent)
        content.view.frame = window.contentView!.bounds
        window.contentView!.addSubview(content.view)
        content.attach(as: TabID(rawValue: 7)) { [recorder] descriptor, arguments in recorder.runs.append((descriptor.id.rawValue, arguments)) }
    }

    @Test func showingTheTabGivesThePageTheKeys() {
        window.makeFirstResponder(content.view)

        #expect(window.firstResponder === content.webView)
    }

    @Test func openLocationSelectsTheAddressInTheField() throws {
        content.focusURL()

        let editor = try #require(content.addressField.currentEditor())
        #expect(window.firstResponder === editor)
        #expect(editor.selectedRange == NSRange(location: 0, length: content.addressField.stringValue.utf16.count))
        #expect(content.addressField.stringValue == "http://127.0.0.1:9/")
    }

    @Test func returnLoadsWhatWasTypedThroughTheLoadCommand() {
        content.focusURL()
        content.addressField.stringValue = "  localhost:3000 "

        content.submitAddress()

        #expect(runs.map(\.0) == ["browser.load"])
        #expect(runs.first?.1 == ["terminal": "7", "url": "localhost:3000"])
    }

    @Test func anEmptyReturnDoesNothing() {
        content.focusURL()
        content.addressField.stringValue = "   "

        content.submitAddress()

        #expect(runs.isEmpty)
    }

    @Test func escapeRestoresTheAddressAndGivesThePageTheKeys() {
        content.focusURL()
        content.addressField.stringValue = "typo"

        content.cancelAddress()

        #expect(content.addressField.stringValue == "http://127.0.0.1:9/")
        #expect(window.firstResponder === content.webView)
    }

    @Test func theReloadButtonStopsAPageThatIsLoadingAndReloadsOneThatIsNot() async throws {
        try content.load(#require(URL(string: "http://127.0.0.1:9/")))
        #expect(content.webView.isLoading)
        content.headerAction(.reloadBrowser)
        for _ in 0 ..< 250 where content.webView.isLoading {
            try? await Task.sleep(for: .milliseconds(20))
        }

        content.headerAction(.reloadBrowser)

        #expect(runs.map(\.0) == ["browser.stop", "browser.reload"])
        #expect(runs.allSatisfy { $0.1 == ["terminal": "7"] })
    }

    @Test func theFieldKeepsWhatTheUserTypesWhileThePageMoves() throws {
        content.focusURL()
        content.addressField.stringValue = "half typed"

        try content.load(#require(URL(string: "http://127.0.0.1:9/other")))

        #expect(content.addressField.stringValue == "half typed")
    }

    /// Catches: the field delegate is not wired to the tab, so the real Return and Escape keys do nothing.
    @Test func theRealReturnAndEscapeKeysInTheFieldReachTheTab() throws {
        content.focusURL()
        content.addressField.stringValue = "localhost:3000"
        let editor = try #require(content.addressField.currentEditor() as? NSTextView)

        editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        #expect(runs.map(\.0) == ["browser.load"])
        editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))

        #expect(window.firstResponder === content.webView)
    }
}
