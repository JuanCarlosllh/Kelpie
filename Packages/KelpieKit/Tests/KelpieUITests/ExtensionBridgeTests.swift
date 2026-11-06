import AppKit
import KelpieCore
import KelpieStore
@testable import KelpieUI
import Testing
import WebKit

/// A real controller and real tabs. The window's part, which runs commands and lists tabs, is played by the test.
@MainActor
final class ExtensionBridgeTests {
    private let id = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
    private static let store = WKWebsiteDataStore(forIdentifier: UUID(uuidString: "6B656C70-6965-4000-8000-746573740001")!)
    private let server: LoopbackServer
    private let window: NSWindow
    private let root: URL
    private let host: ExtensionHost
    private var tabs: [TabID: BrowserContent] = [:]
    private var commands: [(CommandDescriptor, [String: String])] = []
    private var active: TabID?
    private var refusal: TerminalError?

    init() async throws {
        server = try await LoopbackServer(routes: [
            "/": .init(body: "<title>Plain</title><p>Plain page</p>"),
            "/second": .init(body: "<title>Second</title><p>Second page</p>"),
        ])
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        root = FileManager.default.temporaryDirectory.appending(path: "kelpie-bridge-\(UUID().uuidString)")
        host = ExtensionHost(file: ExtensionFile(folder: root.appending(path: "extensions")), configuration: .nonPersistent(), store: Self.store)
        host.bridge.content = { [weak self] in self?.tabs[$0] }
        host.bridge.perform = { [weak self] descriptor, arguments in try self?.perform(descriptor, arguments) }
    }

    deinit {
        MainActor.assumeIsolated {
            tabs.values.forEach { $0.end() }
            host.controller.extensionContexts.forEach { try? host.controller.unload($0) }
        }
        try? FileManager.default.removeItem(at: root)
    }

    /// The part of `MainWindow` the bridge needs: a new tab for `terminal.new`, and focus for `terminal.select`.
    private func perform(_ descriptor: CommandDescriptor, _ arguments: [String: String]) throws {
        commands.append((descriptor, arguments))
        if let refusal { throw refusal }
        switch descriptor.id {
        case CommandDescriptor.openBrowser.id:
            try open(arguments["url"].flatMap(URL.init(string:)) ?? server.url("/"))
        case CommandDescriptor.selectTerminal.id:
            active = arguments["terminal"].flatMap(Int.init).map(TabID.init(rawValue:))
            sync()
        default:
            break
        }
    }

    @discardableResult
    private func open(_ url: URL) throws -> TabID {
        let tab = TabID(rawValue: (tabs.keys.map(\.rawValue).max() ?? 0) + 1)
        let content = try BrowserKind(store: host.store, host: host).content(at: url.absoluteString) { [weak self] in self?.sync() }
        tabs[tab] = content
        active = tab
        sync()
        content.view.frame = window.contentView!.bounds
        window.contentView!.addSubview(content.view)
        return tab
    }

    private func sync() {
        let ids = tabs.keys.sorted()
        let pages = Dictionary(uniqueKeysWithValues: ids.compactMap { id in
            tabs[id].map { (id, ExtensionTabEvents.Page(title: $0.title, url: $0.location, isLoading: $0.isLoading)) }
        })
        host.bridge.sync(.init(tabs: ids, active: active, pages: pages))
    }

    private func install(background: String) async throws {
        let source = root.appending(path: "probe")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let manifest = """
        {"manifest_version": 3, "name": "Kelpie Bridge Probe", "version": "1.0", "permissions": ["storage", "tabs"],
         "host_permissions": ["http://127.0.0.1/*"],
         "content_scripts": [{"matches": ["http://127.0.0.1/*"], "js": ["content.js"], "run_at": "document_end"}],
         "background": {"service_worker": "background.js"}}
        """
        try Data(manifest.utf8).write(to: source.appending(path: "manifest.json"))
        // The result goes to an attribute, because a title written here would reach tabs.onUpdated again.
        let content = """
        const show = (value) => { document.documentElement.dataset.probe = value; };
        browser.storage.onChanged.addListener((changes) => { if (changes.worker) show(changes.worker.newValue); });
        browser.storage.local.get('worker').then((stored) => { if (stored.worker) show(stored.worker); });
        const hello = () => browser.runtime.sendMessage('hello').catch((error) => show('error:' + error.message));
        browser.storage.onChanged.addListener((changes) => { if (changes.ready) hello(); });
        browser.storage.local.get('ready').then((stored) => { if (stored.ready) hello(); });
        """
        try Data(content.utf8).write(to: source.appending(path: "content.js"))
        // The page says hello only once the worker listens, because a message sent while the worker starts is lost.
        try Data((background + "\nbrowser.storage.local.set({ ready: true });").utf8).write(to: source.appending(path: "background.js"))
        try await host.install(from: source, id: id, origin: .store)
    }

    private func probe(_ tab: TabID) async -> String? {
        try? await tabs[tab]?.webView.evaluateJavaScript("document.documentElement.dataset.probe ?? null") as? String
    }

    private func eventually(_ condition: () async -> Bool) async -> Bool {
        for _ in 0 ..< 750 where await !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return await condition()
    }

    @Test("Catches: a content script message lost as 'Tab not found', tabs.query missing a tab, or the wrong tab active")
    func tabsQueryListsEveryBrowserTabAndTheActiveOne() async throws {
        try await install(background: """
        browser.runtime.onMessage.addListener(async () => {
            const tabs = await browser.tabs.query({});
            const active = tabs.filter((tab) => tab.active).map((tab) => new URL(tab.url).pathname);
            await browser.storage.local.set({ worker: tabs.length + ':' + active.join(',') });
        });
        """)
        let first = try open(server.url("/"))
        #expect(await eventually { await probe(first) == "1:/" })

        try open(server.url("/second"))

        #expect(await eventually { await probe(first) == "2:/second" })
    }

    @Test("Catches: tabs.onUpdated silent when a page changes its title, so extensions that follow pages never hear of it")
    func aTitleChangeReachesTabsOnUpdated() async throws {
        try await install(background: """
        browser.runtime.onMessage.addListener(() => { browser.storage.local.set({ worker: 'listening' }); });
        browser.tabs.onUpdated.addListener((tabId, change) => {
            if (change.title) browser.storage.local.set({ worker: 'title:' + change.title });
        });
        """)
        let tab = try open(server.url("/"))
        #expect(await eventually { await probe(tab) == "listening" })

        _ = try await tabs[tab]?.webView.evaluateJavaScript("document.title = 'Renamed'; 1")

        #expect(await eventually { await probe(tab) == "title:Renamed" })
    }

    @Test("Catches: tabs.create opening a tab outside the pane the user works in, or tabs.update bypassing terminal.select")
    func tabActionsRunTheirCommands() async throws {
        host.bridge.pane = { _ in PaneID(rawValue: 7) }
        try await install(background: """
        const seen = [];
        browser.runtime.onMessage.addListener(async (message, sender) => {
            seen.push(sender.tab.id);
            if (seen.length === 1) {
                const made = await browser.tabs.create({ url: new URL('/second', sender.tab.url).href });
                await browser.storage.local.set({ worker: 'created:' + new URL(made.url ?? made.pendingUrl ?? 'about:blank').pathname });
            } else if (seen.length === 2) {
                await browser.tabs.update(seen[0], { active: true });
                await browser.storage.local.set({ worker: 'activated' });
            }
        });
        """)
        let first = try open(server.url("/"))

        #expect(await eventually { await probe(first) == "activated" })
        let opened = commands.filter { $0.0.id == CommandDescriptor.openBrowser.id }.map(\.1)
        #expect(opened.last == ["url": server.url("/second").absoluteString, "pane": "7"])
        let selected = commands.filter { $0.0.id == CommandDescriptor.selectTerminal.id }.map(\.1)
        #expect(selected == [["terminal": String(first.rawValue)]])
        #expect(active == first)
    }

    @Test("Catches: windows.create answered with a window Kelpie never made, so the extension's popup goes nowhere")
    func windowsCreateIsRefused() async throws {
        try await install(background: """
        browser.runtime.onMessage.addListener(async () => {
            const result = await browser.windows.create({}).then(() => 'made', () => 'refused');
            await browser.storage.local.set({ worker: result });
        });
        """)
        let tab = try open(server.url("/"))

        #expect(await eventually { await probe(tab) == "refused" })
    }
}

extension ExtensionBridgeTests {
    private func close(_ tab: TabID) {
        tabs.removeValue(forKey: tab)?.end()
        active = tabs.keys.max()
        sync()
    }

    private func rename(_ tab: TabID, to title: String) async throws {
        _ = try await tabs[tab]?.webView.evaluateJavaScript("document.title = '\(title)'; 1")
    }

    @Test("Catches: tabs.create naming the pane of a tab that is not active, when no browser tab is active in the selected space")
    func aCreateWithNoActiveTabNamesNoPane() async throws {
        host.bridge.pane = { _ in PaneID(rawValue: 7) }
        try await install(background: """
        const log = [];
        const note = (text) => { log.push(text); return browser.storage.local.set({ worker: log.join('|') }); };
        browser.runtime.onMessage.addListener(() => { if (!log.length) note('listening'); });
        browser.tabs.onUpdated.addListener(async (id, change) => {
            if (change.title !== 'go') return;
            note('go');
            try { await browser.tabs.create({ url: 'http://127.0.0.1:\(server.url("/").port ?? 0)/second' }); note('created'); }
            catch (e) { note('err:' + e.message); }
        });
        """)
        let first = try open(server.url("/"))
        #expect(await eventually { await probe(first) == "listening" })
        active = nil
        sync()

        try await rename(first, to: "go")

        #expect(await eventually { await probe(first) == "listening|go|created" })
        let opened = commands.filter { $0.0.id == CommandDescriptor.openBrowser.id }.map(\.1)
        #expect(opened.last == ["url": server.url("/second").absoluteString])
    }

    @Test("Catches: tabs.get still finding a closed tab, or a tab id that changes when another tab opens or closes")
    func tabIdsStayAndClosedTabsLeave() async throws {
        try await install(background: """
        let first;
        browser.runtime.onMessage.addListener((message, sender) => {
            if (first) return;
            first = sender.tab.id;
            browser.storage.local.set({ worker: 'first:' + first });
        });
        browser.tabs.onUpdated.addListener(async (id, change) => {
            if (!change.title || !change.title.startsWith('q')) return;
            const ids = (await browser.tabs.query({})).map((tab) => tab.id);
            const found = await browser.tabs.get(first).then(() => 'alive', () => 'gone');
            await browser.storage.local.set({ worker: change.title + ':' + ids.join(',') + ':' + found });
        });
        """)
        let first = try open(server.url("/"))
        #expect(await eventually { await probe(first)?.hasPrefix("first:") == true })
        let firstID = try #require(await probe(first)?.dropFirst("first:".count))
        let second = try open(server.url("/second"))
        #expect(await eventually { await probe(second) == "first:\(firstID)" })

        try await rename(second, to: "q1")

        #expect(await eventually { await probe(second)?.hasPrefix("q1:\(firstID),") == true })
        let both = try #require(await probe(second))
        #expect(both.hasSuffix(":alive"))
        let secondID = try #require(both.split(separator: ":").dropFirst().first?.split(separator: ",").last)

        close(first)
        try await rename(second, to: "q2")

        #expect(await eventually { await probe(second) == "q2:\(secondID):gone" })
    }
}

/// Each tab action an extension asks for runs the command its menu item runs, for the tab the extension named and nothing more.
@MainActor
struct ExtensionBridgeActionTests {
    @Test("Catches: back and forward swapped, a close that forces, or a command sent for another tab")
    func eachActionRunsItsCommandForItsTab() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "kelpie-actions-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data(#"{"manifest_version": 3, "name": "Actions", "version": "1.0"}"#.utf8).write(to: folder.appending(path: "manifest.json"))
        let context = try await WKWebExtensionContext(for: WKWebExtension(resourceBaseURL: folder))
        let bridge = ExtensionBridge(controller: WKWebExtensionController(configuration: .nonPersistent()))
        var calls: [String] = []
        bridge
            .perform = { descriptor, arguments in
                calls.append(descriptor.id.rawValue + " " + arguments.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " "))
            }
        bridge.sync(.init(tabs: [TabID(rawValue: 7)], active: TabID(rawValue: 7)))
        let tab = try #require(bridge.adapter(of: TabID(rawValue: 7)))
        let actions: [(@escaping (Error?) -> Void) -> Void] = [
            { tab.activate(for: context, completionHandler: $0) },
            { tab.goBack(for: context, completionHandler: $0) },
            { tab.goForward(for: context, completionHandler: $0) },
            { tab.reload(fromOrigin: false, for: context, completionHandler: $0) },
            { tab.loadURL(URL(string: "https://a.example/")!, for: context, completionHandler: $0) },
            { tab.close(for: context, completionHandler: $0) },
        ]

        for action in actions {
            let error: Error? = await withCheckedContinuation { continuation in action { continuation.resume(returning: $0) } }
            #expect(error == nil)
        }

        #expect(calls == [
            "terminal.select terminal=7", "browser.back terminal=7", "browser.forward terminal=7", "browser.reload terminal=7",
            "browser.load terminal=7 url=https://a.example/", "terminal.close terminal=7",
        ])
    }
}

extension ExtensionBridgeTests {
    @Test("Catches: a tab action the window refused reported to the extension as done, as in a worktree being deleted")
    func aRefusedActionReachesTheExtension() async throws {
        refusal = .worktreeDeleting
        try await install(background: """
        browser.runtime.onMessage.addListener(async (message, sender) => {
            const next = new URL('/second', sender.tab.url).href;
            const result = await browser.tabs.update(sender.tab.id, { url: next }).then(() => 'done', () => 'refused');
            await browser.storage.local.set({ worker: result });
        });
        """)
        let tab = try open(server.url("/"))

        #expect(await eventually { await probe(tab) == "refused" })
    }
}
