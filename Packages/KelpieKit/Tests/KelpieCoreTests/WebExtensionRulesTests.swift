import Foundation
@testable import KelpieCore
import Testing

struct WebExtensionRulesTests {
    /// The value is `shasum -a 256` of the path, first 32 hex digits with 0-f read as a-p, as Chrome derives an unpacked id.
    @Test func aFolderGetsTheIdChromeWouldGiveIt() {
        #expect(ExtensionID.forFolder(at: "/Users/me/my-extension") == "ikmkpigpnfjpljibigojomcfepbnhjbl")
    }

    @Test("Catches: reinstalling the same folder spelled another way adds a second copy with empty storage", arguments: [
        "/Users/me/my-extension/", "/Users/me/./my-extension", "/Users/me/other/../my-extension",
    ])
    func oneFolderHasOneId(spelling: String) {
        #expect(ExtensionID.forFolder(at: spelling) == ExtensionID.forFolder(at: "/Users/me/my-extension"))
    }

    @Test func anotherFolderHasAnotherId() {
        #expect(ExtensionID.forFolder(at: "/Users/me/my-extension-2") != ExtensionID.forFolder(at: "/Users/me/my-extension"))
    }

    @Test(arguments: [
        ("ikmkpigpnfjpljibigojomcfepbnhjbl", true),
        ("ikmkpigpnfjpljibigojomcfepbnhjb", false),
        ("ikmkpigpnfjpljibigojomcfepbnhjbq", false),
        ("IKMKPIGPNFJPLJIBIGOJOMCFEPBNHJBL", false),
        ("", false)
    ])
    func anIdIs32LettersFromAToP(id: String, valid: Bool) {
        #expect(ExtensionID.isValid(id) == valid)
    }

    @Test func anInstallTakesAFolderOrAStoreIdOrPage() throws {
        let store = "https://chromewebstore.google.com/detail/ublock-origin-lite/ddkjiahejlhfcafbddmgiahcphecmpfh?hl=es"

        #expect(try ExtensionInstallRequest(arguments: ["path": "/tmp/ext", "grant": "all"]).source == .path("/tmp/ext"))
        #expect(try ExtensionInstallRequest(arguments: ["store": "ddkjiahejlhfcafbddmgiahcphecmpfh", "grant": "all"]).source
            == .store(id: "ddkjiahejlhfcafbddmgiahcphecmpfh"))
        #expect(try ExtensionInstallRequest(arguments: ["store": store, "grant": "all"]).source == .store(id: "ddkjiahejlhfcafbddmgiahcphecmpfh"))
    }

    @Test("Catches: an agent on the socket installs an extension that reads every site without saying so", arguments: [
        ["path": "/tmp/ext"], ["path": "/tmp/ext", "grant": "true"], ["path": "/tmp/ext", "grant": "storage"],
        ["store": "ddkjiahejlhfcafbddmgiahcphecmpfh"],
    ])
    func anInstallNeedsGrantAll(arguments: [String: String]) {
        #expect(throws: CommandError.invalidArguments(
            "grant=all is required, because an install grants every permission and site the extension asks for",
        )) { try ExtensionInstallRequest(arguments: arguments) }
    }

    @Test("Catches: an agent on the socket reads the wrong reason for a refused install", arguments: [
        (["grant": "all"], "path or store is required"),
        (["grant": "all", "path": "/tmp/ext", "store": "ddkjiahejlhfcafbddmgiahcphecmpfh"], "pass path or store, not both"),
        (["grant": "all", "path": "relative/ext"], "path must be absolute"),
        (["grant": "all", "store": "not-an-id"], "store must be an extension id or its Chrome Web Store page"),
        (
            ["grant": "all", "store": "https://evil.example/detail/x/ddkjiahejlhfcafbddmgiahcphecmpfh"],
            "store must be an extension id or its Chrome Web Store page",
        ),
        (["grant": "all", "path": "/tmp/ext", "force": "true"], "unknown argument force"),
    ])
    func aMalformedInstallIsRefused(arguments: [String: String], reason: String) {
        #expect(throws: CommandError.invalidArguments(reason)) { try ExtensionInstallRequest(arguments: arguments) }
    }

    /// uBlock Origin Lite's manifest asks for these, and WebKit on macOS 26.7.1 kept all but `offscreen` and `userScripts`.
    @Test func whatWebKitDroppedIsUnsupported() {
        let manifest: [String: Any] = [
            "permissions": ["activeTab", "alarms", "declarativeNetRequest", "offscreen", "scripting", "storage", "unlimitedStorage", "userScripts"],
        ]
        let kept: Set = ["activeTab", "alarms", "declarativeNetRequest", "scripting", "storage", "unlimitedStorage"]

        #expect(WebExtensionManifest.unsupported(manifest: manifest, recognized: kept) == ["offscreen", "userScripts"])
    }

    @Test("Catches: a site pattern listed as a missing permission, or an optional permission that never shows")
    func sitesAreNotPermissionsAndOptionalOnesCount() {
        let manifest: [String: Any] = [
            "permissions": ["<all_urls>", "https://*.example.com/*", "tabs"],
            "optional_permissions": ["downloads"],
        ]

        #expect(WebExtensionManifest.unsupported(manifest: manifest, recognized: ["tabs"]) == ["downloads"])
    }

    @Test("Catches: an extension that needs its app or a side panel installs as if it works")
    func whatKelpieCannotHonourIsUnsupported() {
        let manifest: [String: Any] = ["permissions": ["nativeMessaging", "storage"], "side_panel": ["default_path": "p.html"], "devtools_page": "d.html"]

        #expect(WebExtensionManifest.unsupported(manifest: manifest, recognized: ["nativeMessaging", "storage"])
            == ["devtools_page", "nativeMessaging", "side_panel"])
    }

    @Test("Catches: a permission asked in both lists shows twice, a malformed entry shows as a blank, and the sheet list is unordered")
    func theListIsSortedUniqueAndSkipsMalformedEntries() {
        let manifest: [String: Any] = [
            "permissions": ["tabs", 7, "bookmarks", ["x": 1]],
            "optional_permissions": ["bookmarks", "alpha"],
        ]

        #expect(WebExtensionManifest.unsupported(manifest: manifest, recognized: ["history"]) == ["alpha", "bookmarks", "tabs"])
    }

    @Test("Catches: a manifest key Kelpie has no UI for is left out of the list, so the extension installs as if it works", arguments: [
        "chrome_url_overrides", "devtools_page", "omnibox", "side_panel",
    ])
    func everyKeyWithoutAUIIsUnsupported(key: String) {
        #expect(WebExtensionManifest.unsupported(manifest: [key: ["x": "y"], "name": "n"], recognized: []) == [key])
    }

    @Test("Catches: a manifest with a permissions string or only site access crashes the sheet or lists a site")
    func manifestsWithoutPermissionListsHaveNothingUnsupported() {
        #expect(WebExtensionManifest.unsupported(manifest: ["permissions": "tabs"], recognized: []).isEmpty)
        #expect(WebExtensionManifest.unsupported(manifest: ["host_permissions": ["<all_urls>"]], recognized: []).isEmpty)
        #expect(WebExtensionManifest.unsupported(manifest: [:], recognized: ["tabs"]).isEmpty)
    }

    @Test("Catches: a near miss of grant=all installs without consent", arguments: [
        ["path": "/tmp/ext", "grant": "ALL"], ["path": "/tmp/ext", "grant": ""], ["path": "/tmp/ext", "grant": "all "],
        ["store": "ddkjiahejlhfcafbddmgiahcphecmpfh", "grant": "any"],
    ])
    func aNearMissOfGrantAllIsRefused(arguments: [String: String]) {
        #expect(throws: CommandError.self) { try ExtensionInstallRequest(arguments: arguments) }
    }

    @Test("Catches: an empty or home-relative source is accepted and fails later, or an empty store beside a path is ignored", arguments: [
        ["grant": "all", "path": ""], ["grant": "all", "store": ""], ["grant": "all", "path": "~/ext"],
        ["grant": "all", "path": "/tmp/ext", "store": ""],
    ])
    func anEmptySourceIsRefused(arguments: [String: String]) {
        #expect(throws: CommandError.self) { try ExtensionInstallRequest(arguments: arguments) }
    }

    @Test("Catches: another spelling of a folder, or a double slash, gets another id from another oracle value", arguments: [
        ("/tmp/ext", "lcfjooiecahccmjaipimfaidcnaihadb"),
        ("/Users/me//Extensions/uBlock", "lkkdjipccicjlbnnfkndngkgnnbkbnhm"),
        ("/Users/me/Extensions/uBlock/", "lkkdjipccicjlbnnfkndngkgnnbkbnhm"),
    ])
    func moreFolderIds(path: String, id: String) {
        #expect(ExtensionID.forFolder(at: path) == id)
    }

    @Test("Catches: a 33-letter id, a digit id or a letter with a combining mark passes the id check", arguments: [
        "ikmkpigpnfjpljibigojomcfepbnhjbla", "01234567890123456789012345678901", "ikmkpigpnfjpljibigojomcfepbnhjbl\u{301}",
        "ikmkpigpnfjpljibigojomcfepbnhjb ", "ikmkpigpnfjpljibigojomcfepbnhjb\n",
    ])
    func moreNonIds(id: String) {
        #expect(!ExtensionID.isValid(id))
    }

    @Test("Catches: an options request that opens a page of no extension, or lands in a pane the caller did not name")
    func anOptionsRequestNamesAnExtension() throws {
        let request = try ExtensionOptionsRequest(arguments: ["extension": "ddkjiahejlhfcafbddmgiahcphecmpfh", "pane": "3"])

        #expect(request.id == "ddkjiahejlhfcafbddmgiahcphecmpfh")
        #expect(request.pane == PaneID(rawValue: 3))
        #expect(throws: CommandError.invalidArguments("extension must be an extension id")) { try ExtensionOptionsRequest(arguments: [:]) }
        #expect(throws: CommandError.invalidArguments("extension must be an extension id")) {
            try ExtensionOptionsRequest(arguments: ["extension": "../ddkjiahejlhfcafbddmgiahcphecmpfh"])
        }
        #expect(throws: CommandError.invalidArguments("unknown argument url")) {
            try ExtensionOptionsRequest(arguments: ["extension": "ddkjiahejlhfcafbddmgiahcphecmpfh", "url": "https://x.example"])
        }
    }

    @Test("Catches: a web URL or a malformed host taken for an extension's page", arguments: [
        ("webkit-extension://ddkjiahejlhfcafbddmgiahcphecmpfh/options.html", "ddkjiahejlhfcafbddmgiahcphecmpfh"),
        ("WEBKIT-EXTENSION://ddkjiahejlhfcafbddmgiahcphecmpfh/", "ddkjiahejlhfcafbddmgiahcphecmpfh"),
        ("webkit-extension://not-an-id/options.html", nil),
        ("https://ddkjiahejlhfcafbddmgiahcphecmpfh/options.html", nil),
        ("chrome-extension://ddkjiahejlhfcafbddmgiahcphecmpfh/options.html", nil),
    ])
    func anExtensionPageNamesItsExtension(url: String, id: String?) throws {
        #expect(try ExtensionPage.id(of: #require(URL(string: url))) == id)
    }

    @Test("Catches: an enable that turns an extension off, a typo in enabled read as on, or a remove of a malformed id")
    func enableAndRemoveNameAnExtension() throws {
        let id = "ddkjiahejlhfcafbddmgiahcphecmpfh"

        #expect(try ExtensionTargetRequest(arguments: ["extension": id], takesEnabled: true).enabled)
        #expect(try !ExtensionTargetRequest(arguments: ["extension": id, "enabled": "false"], takesEnabled: true).enabled)
        #expect(throws: CommandError.invalidArguments("enabled must be true or false")) {
            try ExtensionTargetRequest(arguments: ["extension": id, "enabled": "off"], takesEnabled: true)
        }
        #expect(throws: CommandError.invalidArguments("unknown argument enabled")) {
            try ExtensionTargetRequest(arguments: ["extension": id, "enabled": "false"])
        }
        #expect(throws: CommandError.invalidArguments("extension must be an extension id")) { try ExtensionTargetRequest(arguments: ["extension": "x"]) }
    }

    @Test("Catches: extension.action taking a tab id of 0, a stray argument or no extension, so a socket call acts on the wrong tab")
    func extensionActionNamesAnExtensionAndMaybeATab() throws {
        let id = "ddkjiahejlhfcafbddmgiahcphecmpfh"

        #expect(try ExtensionActionRequest(arguments: ["extension": id]).tab == nil)
        #expect(try ExtensionActionRequest(arguments: ["extension": id, "terminal": "3"]).tab == TabID(rawValue: 3))
        for bad in [["extension": id, "terminal": "0"], ["terminal": "3"], ["extension": id, "enabled": "false"], ["extension": "x"]] {
            #expect(throws: CommandError.self) { try ExtensionActionRequest(arguments: bad) }
        }
    }
}
