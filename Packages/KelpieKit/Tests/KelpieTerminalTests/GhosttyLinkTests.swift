import Foundation
import GhosttyKit
import KelpieCore
@testable import KelpieTerminal
import Testing

/// A ⌘-click on a dev server's address opens it in a browser tab, and every other link keeps Ghostty's own opener.
struct GhosttyLinkTests {
    private func event(for text: String, kind: ghostty_action_open_url_kind_e = GHOSTTY_ACTION_OPEN_URL_KIND_TEXT, extra: String = "") -> SurfaceEvent? {
        let bytes = Array((text + extra).utf8)
        return bytes.withUnsafeBufferPointer { buffer in
            buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: bytes.count) { pointer in
                var action = ghostty_action_s()
                action.tag = GHOSTTY_ACTION_OPEN_URL
                action.action.open_url = ghostty_action_open_url_s(kind: kind, url: pointer, len: UInt(text.utf8.count))
                return GhosttyRuntime.surfaceEvent(action)
            }
        }
    }

    private func opened(_ event: SurfaceEvent?) -> URL? {
        guard case let .openURL(url) = event else { return nil }
        return url
    }

    @Test(arguments: ["http://localhost:3000/", "https://example.com/a?b=1", "HTTP://127.0.0.1:8080"])
    func aWebLinkOpensInABrowserTab(text: String) {
        #expect(opened(event(for: text))?.absoluteString == text)
    }

    /// Ghostty passes a length, and the bytes after it belong to the terminal's buffer, not to the link.
    @Test func onlyTheBytesTheLengthCoversAreTheLink() {
        #expect(opened(event(for: "http://localhost:3000", extra: "/secret and more"))?.absoluteString == "http://localhost:3000")
    }

    @Test func anOSC8LinkToAWebPageOpensToo() {
        #expect(opened(event(for: "https://example.com", kind: GHOSTTY_ACTION_OPEN_URL_KIND_OSC8)) != nil)
    }

    @Test(arguments: ["/Users/me/file.swift", "~/notes.md", "mailto:a@b.c", "file:///etc/hosts", "ssh://host", "", "http://"])
    func otherLinksStayWithGhostty(text: String) {
        #expect(event(for: text) == nil)
    }

    @Test("Catches: a link without a host opens an empty browser tab instead of Ghostty's handler", arguments: [
        "http:///path", "https:///", "http:example.com", "http:/example.com", "https://?q=1",
    ])
    func hostlessWebLinkStaysWithGhostty(text: String) {
        #expect(event(for: text) == nil)
    }

    @Test("Catches: a script, data or view-source scheme reaches the browser through a terminal link", arguments: [
        "javascript:alert(1)", "data:text/html,<b>x</b>", "ftp://example.com/a", "about:blank", "view-source:http://example.com",
    ])
    func nonWebSchemesStayWithGhostty(text: String) {
        #expect(event(for: text) == nil)
    }

    @Test("Catches: a zero length, a missing pointer or invalid UTF-8 crashes the callback or opens a tab")
    func malformedPayloadsAreLeftToGhostty() {
        func raw(_ bytes: [UInt8], len: UInt, nilPointer: Bool = false) -> SurfaceEvent? {
            bytes.withUnsafeBufferPointer { buffer in
                buffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: bytes.count) { pointer in
                    var action = ghostty_action_s()
                    action.tag = GHOSTTY_ACTION_OPEN_URL
                    action.action.open_url = ghostty_action_open_url_s(kind: GHOSTTY_ACTION_OPEN_URL_KIND_TEXT, url: nilPointer ? nil : pointer, len: len)
                    return GhosttyRuntime.surfaceEvent(action)
                }
            }
        }
        let web = Array("http://a.example".utf8)
        #expect(raw(web, len: 0) == nil)
        #expect(raw(web, len: UInt(web.count), nilPointer: true) == nil)
        #expect(raw([0x68, 0x74, 0x74, 0x70, 0x3A, 0x2F, 0x2F, 0xFF, 0xFE, 0x2E, 0x63, 0x6F, 0x6D], len: 13) == nil)
    }

    /// The window runs browser.open with the link's text, so a link that Ghostty hands over must pass that command's own rules.
    @Test("Catches: a link the terminal accepts is refused by browser.open, so the click does nothing", arguments: [
        "HTTP://Example.com/a", "http://localhost:3000/a?b=c&d=e#frag", "http://[::1]:8080/x", "https://user:p%40ss@example.com/p",
    ])
    func aLinkTheTerminalAcceptsPassesTheOpenCommand(text: String) throws {
        let url = try #require(opened(event(for: text)))
        let request = try BrowserOpenRequest(arguments: ["url": url.absoluteString, "beside": "3"])
        #expect(request.url == url)
        #expect(request.beside == TabID(rawValue: 3))
    }
}
