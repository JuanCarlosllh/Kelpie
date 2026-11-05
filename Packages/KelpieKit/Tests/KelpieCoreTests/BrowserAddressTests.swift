import Foundation
@testable import KelpieCore
import Testing

/// What a user types in the URL field must reach a dev server, and nothing outside the web view may open from it.
struct BrowserAddressTests {
    @Test(arguments: [
        ("localhost:3000", "http://localhost:3000"),
        ("127.0.0.1:8080/api", "http://127.0.0.1:8080/api"),
        ("[::1]:3000", "http://[::1]:3000"),
        ("app.localhost", "http://app.localhost"),
        ("example.com/a", "https://example.com/a"),
        ("  https://example.com  ", "https://example.com"),
        ("http://kelpie.test", "http://kelpie.test"),
        ("about:blank", "about:blank"),
    ])
    func textBecomesTheURLThatLoads(text: String, expected: String) {
        #expect(BrowserAddress.url(from: text)?.absoluteString == expected)
    }

    @Test(arguments: ["", "   ", "ftp://example.com", "file:///etc/hosts", "javascript:alert(1)", "mailto:a@b.c", "data:text/html,hi", "about:config"])
    func textThatCannotLoadInATabIsRejected(text: String) {
        #expect(BrowserAddress.url(from: text) == nil)
    }
}

extension BrowserAddressTests {
    // Catches: a port followed by a query or fragment read as a scheme, so the address is rejected
    @Test(arguments: [
        ("localhost:3000?debug=1", "http://localhost:3000?debug=1"),
        ("localhost:3000#top", "http://localhost:3000#top"),
        ("example.com:8443?x=1", "https://example.com:8443?x=1"),
    ])
    func aPortFollowedByAQueryOrFragmentIsNotAScheme(text: String, expected: String) {
        #expect(BrowserAddress.url(from: text)?.absoluteString == expected)
    }

    // Catches: a case-folding or "://" shortcut that lets a script, local file or other scheme into the web view
    @Test(arguments: [
        "JavaScript:alert(1)", "javascript://example.com/%0Aalert(1)", "view-source:https://example.com",
        "ws://example.com", "blob:https://example.com/1", "about:blank?x", "FILE:///etc/passwd",
    ])
    func moreSchemesOutsideHttpAndTheBlankPageAreRejected(text: String) {
        #expect(BrowserAddress.url(from: text) == nil)
    }

    // Catches: an address with no host accepted and handed to the web view
    @Test(arguments: ["http://", "https:///path", "http://:8080", "https://?q=1"])
    func anAddressWithoutAHostIsRejected(text: String) {
        #expect(BrowserAddress.url(from: text) == nil)
    }

    // Catches: words typed into the field turned into a host with percent-encoded spaces
    @Test(arguments: ["hello world", "how do i exit vim", "exa mple.com"])
    func wordsWithSpacesAreNotTurnedIntoAHost(text: String) {
        #expect(BrowserAddress.url(from: text)?.host?.contains("%20") != true)
    }

    // Catches: a suffix or prefix match that sends a public site over cleartext because its name holds "localhost" or an address
    @Test(arguments: [
        ("localhost.evil.test", "https://localhost.evil.test"),
        ("notlocalhost", "https://notlocalhost"),
        ("1.2.3.4.nip.io", "https://1.2.3.4.nip.io"),
        ("LOCALHOST", "http://LOCALHOST"),
    ])
    func onlyRealLocalHostsDefaultToHttp(text: String, expected: String) {
        #expect(BrowserAddress.url(from: text)?.absoluteString == expected)
    }

    // Catches: the blank page rejected when the user pads or capitalises it
    @Test func theBlankPageSurvivesCaseAndPadding() {
        #expect(BrowserAddress.url(from: "  ABOUT:BLANK\n")?.absoluteString == "about:blank")
    }
}
