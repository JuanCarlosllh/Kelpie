import AppKit
import KelpieCore
@testable import KelpieUI
import Testing
import WebKit

/// The extension host rests on WebKit behaviour that no header promises, so these pin it before any host code exists.
@MainActor
final class WebExtensionSpikeTests {
    /// Contexts that share an identifier clash across controllers in one process, so each test makes its own.
    private let id = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
    private var probed: String {
        "probed:\(id):"
    }

    /// One fixed persistent store, as the app's is, so the tests leave one store behind and never reach the user's.
    private static let store = WKWebsiteDataStore(forIdentifier: UUID(uuidString: "6B656C70-6965-4000-8000-746573740001")!)
    private let server: LoopbackServer
    private let window: NSWindow
    private let folder: URL
    private let controller = WKWebExtensionController(configuration: .nonPersistent())

    init() async throws {
        server = try await LoopbackServer(routes: [
            "/": .init(body: "<title>Plain</title><p>Plain page</p>"),
            "/next": .init(body: "<title>Next</title><p>Second page</p>"),
        ])
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        folder = FileManager.default.temporaryDirectory.appending(path: "kelpie-extension-\(UUID().uuidString)")
        try Self.writeFixture(to: folder)
    }

    private static func writeFixture(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest = """
        {"manifest_version": 3, "name": "Kelpie Probe", "version": "1.0", "description": "Spike fixture", "permissions": ["storage"],
         "host_permissions": ["http://127.0.0.1/*"],
         "content_scripts": [{"matches": ["http://127.0.0.1/*"], "js": ["content.js"], "run_at": "document_end"}],
         "background": {"service_worker": "background.js"}}
        """
        try Data(manifest.utf8).write(to: folder.appending(path: "manifest.json"))
        let content = """
        const show = (value) => { document.title = 'probed:' + browser.runtime.id + ':' + value; };
        browser.storage.local.get('worker').then((stored) => show(stored.worker ?? 'none'));
        browser.storage.onChanged.addListener((changes) => { if (changes.worker) show(changes.worker.newValue); });
        """
        try Data(content.utf8).write(to: folder.appending(path: "content.js"))
        try Data("browser.storage.local.set({ worker: 'ran' });".utf8).write(to: folder.appending(path: "background.js"))
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func load(_ url: URL) async throws -> WKWebExtensionContext {
        let context = try await WKWebExtensionContext(for: WKWebExtension(resourceBaseURL: url))
        context.uniqueIdentifier = id
        context.baseURL = URL(string: "webkit-extension://\(id)/")!
        for permission in context.webExtension.requestedPermissions {
            context.setPermissionStatus(.grantedExplicitly, for: permission)
        }
        for pattern in context.webExtension.requestedPermissionMatchPatterns {
            context.setPermissionStatus(.grantedExplicitly, for: pattern)
        }
        try controller.load(context)
        return context
    }

    private func open(_ url: URL) -> BrowserContent {
        let configuration = BrowserContent.configuration(store: Self.store)
        configuration.webExtensionController = controller
        let content = BrowserContent(location: url.absoluteString, configuration: configuration) {}
        content.view.frame = window.contentView!.bounds
        window.contentView!.addSubview(content.view)
        return content
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 250 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    /// WebKit derives the base URL when the context is made, so a host that sets only the identifier moves the extension's origin every launch.
    @Test func settingTheIdentifierAloneLeavesTheBaseURLRandom() async throws {
        let context = try await WKWebExtensionContext(for: WKWebExtension(resourceBaseURL: folder))
        context.uniqueIdentifier = id

        #expect(context.baseURL.host() != id)
    }

    @Test func aContentScriptRunsInATabUnderTheIdentifierKelpieChose() async throws {
        let context = try await load(folder)
        defer { try? controller.unload(context) }
        let content = open(server.url("/"))
        defer { content.end() }

        #expect(context.baseURL.host() == id)
        #expect(await eventually { content.title.hasPrefix(probed) })
    }

    /// The worker starts with `load`, and what it stores must reach content scripts, or extensions that sync settings break.
    @Test func theBackgroundWorkerRunsOnLoadAndItsStorageReachesContentScripts() async throws {
        let context = try await load(folder)
        defer { try? controller.unload(context) }
        let content = open(server.url("/"))
        defer { content.end() }

        #expect(await eventually { content.title == probed + "ran" })
    }

    /// Sign-in popups must run the extension too, so WebKit's popup configuration must keep the controller.
    @Test func aPopupKeepsTheExtension() async throws {
        let context = try await load(folder)
        defer { try? controller.unload(context) }
        let content = open(server.url("/"))
        defer { content.end() }
        #expect(await eventually { content.title.hasPrefix(probed) })
        var popup: BrowserContent?
        content.onPopup = { configuration in
            let opened = BrowserContent(location: BrowserAddress.blank, configuration: configuration) {}
            popup = opened
            return opened.webView
        }

        _ = try await content.webView.evaluateJavaScript("window.open('/next', '_blank'); 'opened'")

        #expect(await eventually { popup?.title.hasPrefix(probed) == true })
        #expect(popup?.webView.configuration.webExtensionController === controller)
        popup?.end()
    }

    /// The store hands out ZIP archives, so WebKit must load one as it loads a folder.
    @Test func aZipArchiveLoadsAsAFolderDoes() async throws {
        let zip = folder.deletingLastPathComponent().appending(path: "\(folder.lastPathComponent).zip")
        let ditto = try Process.run(URL(fileURLWithPath: "/usr/bin/ditto"), arguments: ["-c", "-k", folder.path, zip.path])
        ditto.waitUntilExit()
        defer { try? FileManager.default.removeItem(at: zip) }
        let context = try await load(zip)
        defer { try? controller.unload(context) }
        let content = open(server.url("/"))
        defer { content.end() }

        #expect(context.webExtension.errors.isEmpty)
        #expect(await eventually { content.title.hasPrefix(probed) })
    }

    /// Catches: a host that trusts the store identifier alone and opens tabs on an ephemeral store, where no content script runs.
    @Test func aNonPersistentStoreGetsNoContentScriptUntilPrivateDataIsAllowed() async throws {
        let context = try await load(folder)
        defer { try? controller.unload(context) }
        let configuration = BrowserContent.configuration(store: .nonPersistent())
        configuration.webExtensionController = controller
        let content = BrowserContent(location: server.url("/").absoluteString, configuration: configuration) {}
        let host = try #require(window.contentView)
        content.view.frame = host.bounds
        host.addSubview(content.view)
        defer { content.end() }

        #expect(await eventually { content.title == "Plain" })
        try await Task.sleep(for: .milliseconds(500))
        #expect(content.title == "Plain")
        context.hasAccessToPrivateData = true
        content.reload()
        #expect(await eventually { content.title.hasPrefix(probed) })
    }

    /// The store serves CRX3 files, and WebKit reads one with its signed header still on, so Kelpie keeps the download as it came.
    @Test func aCrxWithItsHeaderStillOnLoadsAndRuns() async throws {
        let zip = folder.deletingLastPathComponent().appending(path: "\(folder.lastPathComponent).zip")
        let ditto = try Process.run(URL(fileURLWithPath: "/usr/bin/ditto"), arguments: ["-c", "-k", folder.path, zip.path])
        ditto.waitUntilExit()
        defer { try? FileManager.default.removeItem(at: zip) }
        let header = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures/crx3-header.bin")
        var crx = try Data(contentsOf: header)
        try crx.append(Data(contentsOf: zip))
        let raw = folder.deletingLastPathComponent().appending(path: "\(folder.lastPathComponent).crx")
        try crx.write(to: raw)
        defer { try? FileManager.default.removeItem(at: raw) }

        let context = try await load(raw)
        defer { try? controller.unload(context) }
        let content = open(server.url("/"))
        defer { content.end() }

        #expect(context.webExtension.errors.isEmpty)
        #expect(await eventually { content.title.hasPrefix(probed) })
    }
}
