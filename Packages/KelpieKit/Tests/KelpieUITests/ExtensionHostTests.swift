import AppKit
import KelpieCore
import KelpieStore
@testable import KelpieUI
import Testing
import WebKit

/// A real controller and a real extension list, so every grant and package goes through WebKit and the disk.
@MainActor
final class ExtensionHostTests {
    /// Contexts that share an identifier clash across controllers in one process, so each test makes its own.
    let id = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
    static let store = WKWebsiteDataStore(forIdentifier: UUID(uuidString: "6B656C70-6965-4000-8000-746573740001")!)
    let server: LoopbackServer
    let window: NSWindow
    let root: URL
    let source: URL
    let file: ExtensionFile
    var hosts: [ExtensionHost] = []
    var tabs: [BrowserContent] = []

    init() async throws {
        server = try await LoopbackServer(routes: ["/": .init(body: "<title>Plain</title><p>Plain page</p>")])
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        root = FileManager.default.temporaryDirectory.appending(path: "kelpie-host-\(UUID().uuidString)")
        source = root.appending(path: "probe")
        file = ExtensionFile(folder: root.appending(path: "extensions"))
        try writeFixture(background: "browser.storage.local.set({ worker: 'ran' });")
    }

    deinit {
        MainActor.assumeIsolated {
            tabs.forEach { $0.end() }
            for host in hosts {
                host.controller.extensionContexts.forEach { try? host.controller.unload($0) }
            }
        }
        try? FileManager.default.removeItem(at: root)
    }

    func writeFixture(background: String, permissions: String = #""storage""#) throws {
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let manifest = """
        {"manifest_version": 3, "name": "Kelpie Probe", "version": "1.0", "permissions": [\(permissions)],
         "host_permissions": ["http://127.0.0.1/*"],
         "content_scripts": [{"matches": ["http://127.0.0.1/*"], "js": ["content.js"], "run_at": "document_end"}],
         "background": {"service_worker": "background.js"}}
        """
        try Data(manifest.utf8).write(to: source.appending(path: "manifest.json"))
        let content = """
        const show = (value) => { document.title = 'probed:' + browser.runtime.id + ':' + value; };
        browser.storage.local.get('worker').then((stored) => show(stored.worker ?? 'none'));
        browser.storage.onChanged.addListener((changes) => { if (changes.worker) show(changes.worker.newValue); });
        """
        try Data(content.utf8).write(to: source.appending(path: "content.js"))
        try Data(background.utf8).write(to: source.appending(path: "background.js"))
    }

    func host(configuration: WKWebExtensionController.Configuration = .nonPersistent()) -> ExtensionHost {
        let host = ExtensionHost(file: file, configuration: configuration, store: Self.store)
        hosts.append(host)
        return host
    }

    func open(in host: ExtensionHost) -> BrowserContent {
        let content = BrowserContent(
            location: server.url("/").absoluteString, configuration: BrowserContent.configuration(store: host.store, extensions: host.controller),
        ) {}
        content.view.frame = window.contentView!.bounds
        window.contentView!.addSubview(content.view)
        tabs.append(content)
        return content
    }

    func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 750 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    var probed: String {
        "probed:\(id):"
    }

    @Test("Catches: an install that saves its grants but never loads, or loads without the site grant so no content script runs")
    func anInstallRunsItsContentScriptInANewTab() async throws {
        let host = host()

        let entry = try await host.install(from: source, id: id, origin: .file(path: source.path))

        #expect(entry.permissions == ["storage"])
        #expect(entry.sites == ["http://127.0.0.1/*"])
        #expect(file.load().extensions == [entry])
        let content = open(in: host)
        #expect(await eventually { content.title == probed + "ran" })
    }

    @Test("Catches: grants that live only in the first controller, so after a relaunch the extension loads with nothing granted")
    func aSecondHostLoadsItWithItsGrants() async throws {
        let first = host()
        try await first.install(from: source, id: id, origin: .store)
        first.controller.extensionContexts.forEach { try? first.controller.unload($0) }
        let second = host()

        await second.loadAll()

        let context = try #require(second.controller.extensionContexts.first)
        #expect(context.uniqueIdentifier == id)
        #expect(context.permissionStatus(for: .storage) == .grantedExplicitly)
        let content = open(in: second)
        #expect(await eventually { content.title.hasPrefix(probed) })
    }

    @Test("Catches: a disable that only flips the list, so the content script keeps running and returns at the next launch")
    func aDisabledExtensionStopsOnTheNextLoad() async throws {
        let host = host()
        try await host.install(from: source, id: id, origin: .store)
        let content = open(in: host)
        #expect(await eventually { content.title.hasPrefix(probed) })

        try await host.setEnabled(id, false)
        content.reload()

        #expect(await eventually { content.title == "Plain" })
        try await Task.sleep(for: .milliseconds(500))
        #expect(content.title == "Plain")
        #expect(file.load().extensions.map(\.enabled) == [false])
        let relaunched = self.host()
        await relaunched.loadAll()
        #expect(relaunched.controller.extensionContexts.isEmpty)
    }

    @Test("Catches: a remove that leaves the package or the extension's storage, so a reinstall finds the old data")
    func aRemoveDeletesTheEntryThePackageAndTheData() async throws {
        // Only a persistent controller reports data records.
        let host = try host(configuration: .init(identifier: #require(UUID(uuidString: "6B656C70-6965-4000-8000-746573740002"))))
        try await host.install(from: source, id: id, origin: .store)
        let content = open(in: host)
        #expect(await eventually { content.title == probed + "ran" })
        let types = WKWebExtensionController.allExtensionDataTypes
        #expect(await !host.controller.dataRecords(ofTypes: types).filter { $0.uniqueIdentifier == id }.isEmpty)

        try await host.remove(id)

        #expect(file.load().extensions.isEmpty)
        #expect(file.package(id: id, version: "1.0") == nil)
        #expect(host.controller.extensionContexts.isEmpty)
        #expect(await host.controller.dataRecords(ofTypes: types).filter { $0.uniqueIdentifier == id }.allSatisfy { $0.totalSizeInBytes == 0 })
    }

    @Test("Catches: an install before the launch load saves a list that holds only the new extension, so every other one is lost")
    func anInstallBeforeTheLaunchLoadKeepsTheOthers() async throws {
        let first = host()
        let kept = try await first.install(from: source, id: id, origin: .store)
        first.controller.extensionContexts.forEach { try? first.controller.unload($0) }
        let other = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })

        let added = try await host().install(from: source, id: other, origin: .store)

        #expect(file.load().extensions == [kept, added])
    }

    @Test("Catches: a worker that throws at start is lost silently, so the user sees an extension that does nothing")
    func aThrowingBackgroundScriptReportsAnError() async throws {
        try writeFixture(background: "throw new Error('kelpie probe');")
        let host = host()

        try await host.install(from: source, id: id, origin: .store)

        #expect(await eventually { !host.errors(of: id).isEmpty })
    }

    @Test("Catches: native messaging reaching an app Kelpie never vetted")
    func nativeMessagingGetsAnError() async throws {
        try writeFixture(
            background: """
            browser.runtime.sendNativeMessage('dev.kelpie.none', {}).then(
                () => browser.storage.local.set({ worker: 'answered' }), () => browser.storage.local.set({ worker: 'refused' }));
            """,
            permissions: #""storage", "nativeMessaging""#,
        )
        let host = host()

        try await host.install(from: source, id: id, origin: .store)

        let content = open(in: host)
        #expect(await eventually { content.title == probed + "refused" })
    }

    @Test("Catches: a run-time request granted with no one to ask, so an extension gains a permission the install sheet never showed")
    func aRunTimePermissionRequestIsDenied() async throws {
        let host = host()
        try await host.install(from: source, id: id, origin: .store)
        let context = try #require(host.controller.extensionContexts.first)
        var permissions: Set<WKWebExtension.Permission>?
        var patterns: Set<WKWebExtension.MatchPattern>?
        var urls: Set<URL>?

        host.webExtensionController(host.controller, promptForPermissions: [.tabs], in: nil, for: context) { allowed, _ in permissions = allowed }
        let everySite = try WKWebExtension.MatchPattern(string: "<all_urls>")
        host.webExtensionController(host.controller, promptForPermissionMatchPatterns: [everySite], in: nil, for: context) { allowed, _ in
            patterns = allowed
        }
        host.webExtensionController(host.controller, promptForPermissionToAccess: [server.url("/")], in: nil, for: context) { allowed, _ in
            urls = allowed
        }

        #expect(permissions == [])
        #expect(patterns == [])
        #expect(urls == [])
    }
}
