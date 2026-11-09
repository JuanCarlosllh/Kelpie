import AppKit
import KelpieCore
import KelpieStore
@testable import KelpieUI
import Testing
import WebKit

/// A real controller and real tabs built through `BrowserKind`, so each header reads the actions WebKit keeps.
@MainActor
final class ExtensionHeaderTests {
    private let id = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
    private static let store = WKWebsiteDataStore(forIdentifier: UUID(uuidString: "6B656C70-6965-4000-8000-746573740001")!)
    private let server: LoopbackServer
    private let window: NSWindow
    private let root: URL
    private let host: ExtensionHost
    private var tabs: [TabID: BrowserContent] = [:]

    init() async throws {
        server = try await LoopbackServer(routes: ["/": .init(body: "<title>Plain</title><p>Plain page</p>")])
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        root = FileManager.default.temporaryDirectory.appending(path: "kelpie-header-\(UUID().uuidString)")
        host = ExtensionHost(file: ExtensionFile(folder: root.appending(path: "extensions")), configuration: .nonPersistent(), store: Self.store)
        host.bridge.content = { [weak self] in self?.tabs[$0] }
        host.bridge.perform = { _, _ in }
    }

    isolated deinit {
        host.popup?.popover?.close()
        tabs.values.forEach { $0.end() }
        host.controller.extensionContexts.forEach { try? host.controller.unload($0) }
        try? FileManager.default.removeItem(at: root)
    }

    private func install() async throws {
        let source = root.appending(path: "probe")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let files = [
            "manifest.json": """
            {"manifest_version": 3, "name": "Header Probe", "version": "1.0",
             "action": {"default_title": "Probe", "default_popup": "popup.html"}, "background": {"service_worker": "background.js"}}
            """,
            "popup.html": "<title>Popup</title><p>Popup</p>",
            "background.js": "browser.action.setBadgeText({ text: '7' });",
        ]
        for (name, text) in files {
            try Data(text.utf8).write(to: source.appending(path: name))
        }
        try await host.install(from: source, id: id, origin: .store)
    }

    @discardableResult
    private func open(_ location: String, width: Double = 900) throws -> TabID {
        let tab = TabID(rawValue: (tabs.keys.map(\.rawValue).max() ?? 0) + 1)
        let content = try BrowserKind(store: host.store, host: host).content(at: location) {}
        content.attach(as: tab) { _, _ in }
        tabs[tab] = content
        host.bridge.sync(.init(tabs: tabs.keys.sorted(), active: tab))
        content.view.frame = NSRect(x: 0, y: 0, width: width, height: 600)
        window.contentView!.addSubview(content.view)
        content.view.layoutSubtreeIfNeeded()
        return tab
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 750 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    @Test("Catches: a header that never shows an extension, or keeps the old badge after the extension changes it")
    func theHeaderFollowsEachExtensionAndItsBadge() async throws {
        let content = try #require(try tabs[open(server.url("/").absoluteString)])

        try await install()

        let expected = BrowserHeader.Extension(id: id, label: "Probe", badge: "7", isEnabled: true)
        #expect(await eventually { content.shownHeader.extensions == [expected] })
    }

    @Test("Catches: an extension's button that does nothing, or a popup that state cannot see")
    func anActionShowsItsPopupForItsTab() async throws {
        try await install()
        let tab = try open(server.url("/").absoluteString)
        window.orderFront(nil)
        defer { window.orderOut(nil) }

        try host.performAction(id, in: tab)

        #expect(await eventually { host.popup?.snapshot != nil })
        #expect(host.popup?.snapshot?.terminal == tab)
        #expect(host.popup?.snapshot?.extension == id)
        #expect(host.popup?.snapshot?.window != nil)
    }

    @Test("Catches: Add to Kelpie on a page that is no store detail page, or missing on one")
    func addToKelpieFollowsTheStorePage() throws {
        let store = try #require(try tabs[open("https://chromewebstore.google.com/detail/ublock-origin-lite/ddkjiahejlhfcafbddmgiahcphecmpfh")])
        let web = try #require(try tabs[open(server.url("/").absoluteString)])

        #expect(store.headerState.storeID == "ddkjiahejlhfcafbddmgiahcphecmpfh")
        #expect(web.headerState.storeID == nil)
    }

    @Test("Catches: buttons that push the address field off a narrow header, or stay folded once it widens")
    func aNarrowHeaderFoldsTheButtons() throws {
        let content = try #require(try tabs[open(server.url("/").absoluteString, width: 600)])
        #expect(content.shownHeader.folds)

        content.view.frame.size.width = 900
        content.view.layoutSubtreeIfNeeded()

        #expect(!content.shownHeader.folds)
    }

    @Test("Catches: a badge one tab set that shows on every tab, or a global badge that hides a tab's own")
    func aBadgeBelongsToItsTab() async throws {
        let first = try #require(try tabs[open(server.url("/").absoluteString)])
        let second = try #require(try tabs[open(server.url("/").absoluteString)])
        let source = root.appending(path: "per-tab")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let script = "browser.action.setBadgeText({ text: 'G' }); browser.tabs.query({}).then(t => browser.action.setBadgeText({ text: 'A', tabId: t[0].id }));"
        let files = [
            "manifest.json": """
            {"manifest_version": 3, "name": "Per Tab", "version": "1.0", "permissions": ["tabs"],
             "action": {"default_title": "Per Tab"}, "background": {"service_worker": "background.js"}}
            """,
            "background.js": script,
        ]
        for (name, text) in files {
            try Data(text.utf8).write(to: source.appending(path: name))
        }

        try await host.install(from: source, id: id, origin: .store)

        #expect(await eventually { first.shownHeader.extensions.first?.badge == "A" })
        #expect(second.shownHeader.extensions.first?.badge == "G")
    }

    @Test("Catches: a header that keeps the button of an extension that was turned off")
    func turningAnExtensionOffTakesItsButtonAway() async throws {
        let content = try #require(try tabs[open(server.url("/").absoluteString)])
        try await install()
        #expect(await eventually { content.shownHeader.extensions.count == 1 })

        try await host.setEnabled(id, false)

        #expect(await eventually { content.shownHeader.extensions.isEmpty })
    }

    @Test("Catches: Add to Kelpie read once at load, so pushState into a store page never shows it and out of it never hides it")
    func addToKelpieFollowsPushState() async throws {
        let content = try #require(try tabs[open("about:blank")])
        let base = try #require(URL(string: "https://chromewebstore.google.com/search/x"))
        content.webView.loadHTMLString("<p>store</p>", baseURL: base)
        #expect(await eventually { content.webView.url == base && !content.webView.isLoading })
        #expect(content.shownHeader.storeID == nil)

        _ = try await content.webView.evaluateJavaScript("history.pushState({}, '', '/detail/ublock/\(id)'); 1")
        #expect(await eventually { content.shownHeader.storeID == id })

        _ = try await content.webView.evaluateJavaScript("history.pushState({}, '', '/category/extensions'); 1")
        #expect(await eventually { content.shownHeader.storeID == nil })
    }

    @Test("Catches: Add to Kelpie on the store page of an installed extension that is off, where a click installs it again over its grants")
    func addToKelpieHidesForAnyInstalledExtension() async throws {
        try await install()
        try await host.setEnabled(id, false)
        let store = try #require(try tabs[open("https://chromewebstore.google.com/detail/probe/\(id)")])

        #expect(store.headerState.storeID == nil)

        try await host.remove(id)
        #expect(await eventually { store.shownHeader.storeID == id })
    }

    @Test("Catches: a button the extension turned off that still runs from the socket, shows as on, or runs for another tab")
    func aDisabledActionIsGreyAndRefused() async throws {
        let tab = try open(server.url("/").absoluteString)
        let content = try #require(tabs[tab])
        let source = root.appending(path: "off")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let manifest = #"{"manifest_version": 3, "name": "Off", "version": "1.0", "action": {}, "background": {"service_worker": "background.js"}}"#
        try Data(manifest.utf8).write(to: source.appending(path: "manifest.json"))
        try Data("browser.action.disable();".utf8).write(to: source.appending(path: "background.js"))

        try await host.install(from: source, id: id, origin: .store)

        #expect(await eventually { content.shownHeader.extensions.first?.isEnabled == false })
        #expect(throws: ExtensionHostError.actionDisabled) { try self.host.performAction(self.id, in: tab) }
        #expect(throws: ExtensionHostError.noWindow) { try self.host.performAction(self.id, in: TabID(rawValue: 99)) }
    }

    @Test("Catches: a fold width off by one, so the header folds at exactly the width it was meant to keep its buttons")
    func theHeaderFoldsJustBelowItsFoldWidth() throws {
        let content = try #require(try tabs[open(server.url("/").absoluteString, width: 699)])
        #expect(content.shownHeader.folds)

        content.view.frame.size.width = BrowserHeader.State.foldWidth
        content.view.layoutSubtreeIfNeeded()

        #expect(!content.shownHeader.folds)
    }
}
