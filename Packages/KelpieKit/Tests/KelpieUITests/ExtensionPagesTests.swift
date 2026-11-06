import AppKit
import KelpieCore
import KelpieStore
@testable import KelpieUI
import Testing
import WebKit

/// A real controller and real tabs, built through `BrowserKind` as the window builds them.
@MainActor
final class ExtensionPagesTests {
    private let id = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
    private let stranger = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
    private static let store = WKWebsiteDataStore(forIdentifier: UUID(uuidString: "6B656C70-6965-4000-8000-746573740001")!)
    private let server: LoopbackServer
    private let window: NSWindow
    private let root: URL
    private let host: ExtensionHost
    private var tabs: [TabID: BrowserContent] = [:]
    private var commands: [(CommandDescriptor, [String: String])] = []

    init() async throws {
        let frame = { (owner: String) in
            """
            <title>Host</title>
            <script>addEventListener('message', (event) => { if (event.data === 'framed') document.title = 'framed'; });</script>
            <iframe src="webkit-extension://\(owner)/frame.html"></iframe>
            """
        }
        server = try await LoopbackServer(routes: [
            "/": .init(body: "<title>Plain</title><p>Plain page</p>"),
            "/framed": .init(body: frame(id)),
            "/stranger": .init(body: frame(stranger)),
        ])
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        root = FileManager.default.temporaryDirectory.appending(path: "kelpie-pages-\(UUID().uuidString)")
        host = ExtensionHost(file: ExtensionFile(folder: root.appending(path: "extensions")), configuration: .nonPersistent(), store: Self.store)
        host.bridge.content = { [weak self] in self?.tabs[$0] }
        host.bridge.perform = { [weak self] descriptor, arguments in self?.commands.append((descriptor, arguments)) }
        try await install()
    }

    isolated deinit {
        tabs.values.forEach { $0.end() }
        host.controller.extensionContexts.forEach { try? host.controller.unload($0) }
        try? FileManager.default.removeItem(at: root)
    }

    private func install() async throws {
        let source = root.appending(path: "probe")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let files = [
            "manifest.json": """
            {"manifest_version": 3, "name": "Kelpie Pages Probe", "version": "1.0", "permissions": ["storage"],
             "options_page": "options.html", "host_permissions": ["http://127.0.0.1/*"],
             "web_accessible_resources": [{"resources": ["frame.html", "frame.js"], "matches": ["http://127.0.0.1/*"]}]}
            """,
            "options.html": "<title>Probe Options</title><p>Options</p>",
            "frame.html": "<title>Frame</title><script src=\"frame.js\"></script>",
            "frame.js": "parent.postMessage('framed', '*');",
        ]
        for (name, text) in files {
            try Data(text.utf8).write(to: source.appending(path: name))
        }
        try await host.install(from: source, id: id, origin: .store)
    }

    @discardableResult
    private func open(_ location: String) throws -> TabID {
        let tab = TabID(rawValue: (tabs.keys.map(\.rawValue).max() ?? 0) + 1)
        let content = try BrowserKind(store: host.store, host: host).content(at: location) {}
        tabs[tab] = content
        host.bridge.sync(.init(tabs: tabs.keys.sorted(), active: tab))
        content.view.frame = window.contentView!.bounds
        window.contentView!.addSubview(content.view)
        return tab
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 750 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    @Test("Catches: an options page opened in a plain web view, where WebKit cancels every extension URL")
    func anOptionsPageOpensInAViewOfItsExtension() async throws {
        let options = try host.optionsPage(of: id)

        let tab = try open(options.absoluteString)

        let content = try #require(tabs[tab])
        #expect(await eventually { content.title == "Probe Options" })
        #expect(content.isExtensionPage)
        #expect(content.location == options.absoluteString)
    }

    @Test("Catches: a web link followed inside the extension's view, where the web page fails to load")
    func aWebLinkInAnExtensionPageOpensAWebTab() async throws {
        let options = try host.optionsPage(of: id)
        let content = try #require(try tabs[open(options.absoluteString)])
        var opened: URL?
        content.onOpen = { opened = $0 }
        #expect(await eventually { content.title == "Probe Options" })

        _ = try await content.webView.evaluateJavaScript("location.href = '\(server.url("/").absoluteString)'; 1")

        #expect(await eventually { opened == server.url("/") })
        #expect(content.location == options.absoluteString)
    }

    @Test("Catches: a web page that navigates itself to an extension's page and reads what it shows")
    func aWebPageCannotShowAnExtensionPage() async throws {
        let content = try #require(try tabs[open(server.url("/").absoluteString)])
        #expect(await eventually { content.title == "Plain" })

        _ = try await content.webView.evaluateJavaScript("location.href = '\(host.optionsPage(of: id).absoluteString)'; 1")

        #expect(await eventually { content.problem == "Kelpie opens an extension's pages only from the extension." })
        #expect(content.title == "Plain")
    }

    @Test("Catches: a link to the page of an extension that is not running cancelled with no word in the header")
    func aPageOfAnExtensionThatIsNotRunningSaysSo() async throws {
        let content = try #require(try tabs[open(server.url("/").absoluteString)])
        #expect(await eventually { content.title == "Plain" })

        _ = try await content.webView.evaluateJavaScript("location.href = 'webkit-extension://\(stranger)/options.html'; 1")

        #expect(await eventually { content.problem == "Kelpie does not run that extension, so its page cannot open." })
    }

    @Test("Catches: every extension frame cancelled, so a picker frame never shows, or a frame of an extension that is not running loads")
    func anExtensionFrameLoadsOnlyForALoadedExtension() async throws {
        let framed = try #require(try tabs[open(server.url("/framed").absoluteString)])
        let stranger = try #require(try tabs[open(server.url("/stranger").absoluteString)])

        #expect(await eventually { framed.title == "framed" })
        #expect(await eventually { stranger.title == "Host" && !stranger.isLoading })
        try await Task.sleep(for: .milliseconds(500))
        #expect(stranger.title == "Host")
    }

    @Test("Catches: a saved page of a removed or disabled extension restored at launch as a blank or broken tab")
    func aPageComesBackOnlyWhileItsExtensionIsOn() async throws {
        let options = try host.optionsPage(of: id).absoluteString
        let kind = BrowserKind(store: host.store, host: host)
        #expect(kind.exists(options))
        #expect(kind.exists(server.url("/").absoluteString))
        #expect(!kind.exists("webkit-extension://\(stranger)/options.html"))
        #expect(throws: ExtensionHostError.notLoaded) { try kind.open("webkit-extension://\(stranger)/options.html") {} }

        try await host.setEnabled(id, false)

        #expect(!kind.exists(options))
        try await host.remove(id)
        #expect(!kind.exists(options))
    }

    @Test("Catches: a removed extension's page left open, where nothing answers it any more, or a web tab closed with it")
    func aRemoveClosesOnlyItsPages() async throws {
        let page = try open(host.optionsPage(of: id).absoluteString)
        try open(server.url("/").absoluteString)

        try await host.remove(id)

        let closed = commands.filter { $0.0.id == CommandDescriptor.closeTerminal.id }.map(\.1)
        #expect(closed == [["terminal": String(page.rawValue), "force": "true"]])
    }

    @Test("Catches: a reinstall that unloads the old context and leaves its page open on a context that no longer runs")
    func aReinstallClosesThePagesOfTheOldContext() async throws {
        let page = try open(host.optionsPage(of: id).absoluteString)

        try await host.install(from: root.appending(path: "probe"), id: id, origin: .store)

        let closed = commands.filter { $0.0.id == CommandDescriptor.closeTerminal.id }.map(\.1)
        #expect(closed == [["terminal": String(page.rawValue), "force": "true"]])
    }

    @Test("Catches: an extension without an options page given a tab, or an unloaded extension reported as having none")
    func anExtensionWithoutOptionsHasNoPage() async throws {
        #expect(throws: ExtensionHostError.notLoaded) { try host.optionsPage(of: stranger) }
        let source = root.appending(path: "plain")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data(#"{"manifest_version": 3, "name": "Plain", "version": "1.0"}"#.utf8).write(to: source.appending(path: "manifest.json"))
        try await host.install(from: source, id: stranger, origin: .store)

        #expect(throws: ExtensionHostError.noOptions) { try host.optionsPage(of: stranger) }
    }

    @Test("Catches: a disable that leaves the extension's pages open on a context that no longer runs")
    func aDisableClosesItsPages() async throws {
        let page = try open(host.optionsPage(of: id).absoluteString)

        try await host.setEnabled(id, false)

        let closed = commands.filter { $0.0.id == CommandDescriptor.closeTerminal.id }.map(\.1)
        #expect(closed == [["terminal": String(page.rawValue), "force": "true"]])
    }

    @Test("Catches: a saved page dropped at launch because the window checks it before the extensions load")
    func aSavedPageComesBackBeforeItsExtensionLoads() throws {
        let options = try host.optionsPage(of: id).absoluteString
        let launching = ExtensionHost(file: ExtensionFile(folder: root.appending(path: "extensions")), configuration: .nonPersistent(), store: Self.store)
        let kind = BrowserKind(store: launching.store, host: launching)

        #expect(kind.exists(options))
        #expect(throws: ExtensionHostError.notLoaded) { try kind.open(options) {} }
    }

    @Test("Catches: runtime.openOptionsPage answered without opening the page, or opening another extension's")
    func anOptionsRequestRunsTheOptionsCommand() async throws {
        let context = try #require(host.controller.extensionContexts.first)
        var answered = false

        host.webExtensionController(host.controller, openOptionsPageFor: context) { error in answered = error == nil }

        #expect(await eventually { answered })
        let asked = commands.filter { $0.0.id == CommandDescriptor.openExtensionOptions.id }.map(\.1)
        #expect(asked == [["extension": id]])
    }

    @Test("Catches: a frame of an installed extension that is turned off still loading in a web page")
    func aFrameOfADisabledExtensionStaysEmpty() async throws {
        try await host.setEnabled(id, false)

        let framed = try #require(try tabs[open(server.url("/framed").absoluteString)])

        #expect(await eventually { framed.title == "Host" && !framed.isLoading })
        try await Task.sleep(for: .milliseconds(500))
        #expect(framed.title == "Host")
    }

    @Test(
        "Catches: an extension page that opens another of its pages with window.open, where the popup tab is refused and left blank",
        .disabled("story 207-7e97: MainWindow.adoptPopup builds popups of extension pages as web tabs"),
    )
    func aPopupOfAnExtensionPageLoadsAnExtensionPage() async throws {
        let options = try host.optionsPage(of: id)
        let opener = try #require(try tabs[open(options.absoluteString)])
        opener.webView.configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        var popup: BrowserContent?
        opener.onPopup = { [unowned self] configuration in
            let content = BrowserContent(location: BrowserAddress.blank, configuration: configuration) {}
            content.view.frame = window.contentView!.bounds
            window.contentView!.addSubview(content.view)
            popup = content
            return content.webView
        }
        #expect(await eventually { opener.title == "Probe Options" })

        _ = try await opener.webView.evaluateJavaScript("window.open(new URL('options.html', location.href).href); 1")

        #expect(await eventually { popup?.title == "Probe Options" })
        #expect(popup?.problem == nil)
        popup?.end()
    }
}
