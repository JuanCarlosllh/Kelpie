import Foundation
@testable import KelpieCore
import Testing

struct BrowserRequestsTests {
    @Test func openTakesAURLAndAPane() throws {
        let request = try BrowserOpenRequest(arguments: ["url": "localhost:3000", "pane": "2"])

        #expect(request.url?.absoluteString == "http://localhost:3000")
        #expect(request.pane == PaneID(rawValue: 2))
        #expect(request.beside == nil)
    }

    @Test func openWithoutAURLIsABlankTab() throws {
        #expect(try BrowserOpenRequest(arguments: [:]).url == nil)
    }

    @Test(arguments: [
        ["url": "file:///etc/hosts"],
        ["pane": "1", "beside": "2"],
        ["beside": "x"],
        ["path": "/tmp"],
    ])
    func openRefusesWhatItCannotPlaceOrLoad(arguments: [String: String]) {
        #expect(throws: CommandError.self) { try BrowserOpenRequest(arguments: arguments) }
    }

    @Test func loadNeedsAURLAndTakesATab() throws {
        let request = try BrowserLoadRequest(arguments: ["url": "example.com", "terminal": "4"])

        #expect(request.url.absoluteString == "https://example.com")
        #expect(request.tab == TabID(rawValue: 4))
        #expect(throws: CommandError.self) { try BrowserLoadRequest(arguments: ["terminal": "4"]) }
        #expect(throws: CommandError.self) { try BrowserLoadRequest(arguments: ["url": "javascript:x"]) }
    }

    @Test func aGivenStoreIdentifierWins() {
        let given = UUID()

        let id = BrowserStoreID.resolve(environment: ["KELPIE_BROWSER_STORE": given.uuidString, "KELPIE_SESSIONS": "/a"], variant: "debug")

        #expect(id == given)
    }

    /// Worktrees must never share cookies, and relaunching one must find its own again.
    @Test func eachSessionsFolderHasItsOwnLastingStore() {
        let first = BrowserStoreID.resolve(environment: ["KELPIE_SESSIONS": "/a"], variant: "debug")

        #expect(first == BrowserStoreID.resolve(environment: ["KELPIE_SESSIONS": "/a", "KELPIE_BROWSER_STORE": ""], variant: "debug"))
        #expect(first != BrowserStoreID.resolve(environment: ["KELPIE_SESSIONS": "/b"], variant: "debug"))
    }

    @Test func eachVariantHasAStoreWithoutVariables() {
        let release = BrowserStoreID.resolve(environment: [:], variant: "release")

        #expect(release == BrowserStoreID.resolve(environment: ["KELPIE_BROWSER_STORE": "not a uuid"], variant: "release"))
        #expect(release != BrowserStoreID.resolve(environment: [:], variant: "debug"))
    }
}

extension BrowserRequestsTests {
    // Catches: open accepting a malformed or zero ID, an empty or unsafe address, or an argument it does not place
    @Test(arguments: [
        ["url": "javascript:alert(1)"], ["url": ""], ["url": "   "], ["pane": "0"], ["pane": "-2"], ["pane": "x"],
        ["beside": "0"], ["terminal": "3"], ["url": "https://a.test", "direction": "right"],
    ])
    func openRejectsMoreWhatItCannotPlace(arguments: [String: String]) {
        #expect(throws: CommandError.self) { try BrowserOpenRequest(arguments: arguments) }
    }

    // Catches: a blank-page open that drops the terminal it must open beside
    @Test func openWithoutAnAddressStillCarriesTheTerminalItOpensBeside() throws {
        let request = try BrowserOpenRequest(arguments: ["beside": "4"])

        #expect(request.url == nil)
        #expect(request.beside == TabID(rawValue: 4))
        #expect(request.pane == nil)
    }

    // Catches: load accepting a target it cannot resolve, an empty address or an argument meant for open
    @Test(arguments: [
        [String: String](), ["terminal": "2"], ["url": "https://a.test", "terminal": "0"],
        ["url": "https://a.test", "pane": "1"], ["url": "https://a.test", "beside": "1"], ["url": ""],
    ])
    func loadRejectsAMissingOrMisplacedTarget(arguments: [String: String]) {
        #expect(throws: CommandError.self) { try BrowserLoadRequest(arguments: arguments) }
    }

    // Catches: load requiring a terminal, so the selected tab can never be the target
    @Test func loadWithoutATerminalTargetsTheSelectedTab() throws {
        let request = try BrowserLoadRequest(arguments: ["url": "localhost:3000"])

        #expect(request.tab == nil)
        #expect(request.url.absoluteString == "http://localhost:3000")
    }

    // Catches: a change of the derivation, which would orphan every checkout's saved cookies and logins
    @Test func theStoreOfAKnownCheckoutNeverChangesBetweenReleases() {
        let id = BrowserStoreID.resolve(environment: ["KELPIE_SESSIONS": "/tmp/kelpie-golden"], variant: "debug")

        #expect(id.uuidString == "64BF2EDC-32F6-58B8-91E0-33ECE0146911")
    }

    // Catches: an empty KELPIE_SESSIONS seeding a store that all variants share
    @Test func emptySessionsFallBackToTheVariant() {
        let debug = BrowserStoreID.resolve(environment: ["KELPIE_SESSIONS": ""], variant: "debug")

        #expect(debug == BrowserStoreID.resolve(environment: [:], variant: "debug"))
        #expect(debug != BrowserStoreID.resolve(environment: ["KELPIE_SESSIONS": ""], variant: "release"))
    }
}
