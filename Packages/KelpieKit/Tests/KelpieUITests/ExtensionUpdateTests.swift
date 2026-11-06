import AppKit
import CryptoKit
import Foundation
import KelpieCore
import KelpieStore
@testable import KelpieUI
import Testing
import WebKit

/// Version 1.0 installs from a folder as a store extension, and a TLS update service on 127.0.0.1 offers the next package.
@MainActor
final class ExtensionUpdateTests {
    private static let store = WKWebsiteDataStore(forIdentifier: UUID(uuidString: "6B656C70-6965-4000-8000-746573740001")!)
    private static let controller = UUID(uuidString: "6B656C70-6965-4000-8000-746573740003")!
    private static let first = "browser.storage.local.set({ kept: 'from-1.0' }).then(() => browser.action.setBadgeText({ text: '1' }));"
    static let second = "browser.storage.local.get('kept').then((v) => browser.action.setBadgeText({ text: String(v.kept) }));"
    let id = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
    private let root = FileManager.default.temporaryDirectory.appending(path: "kelpie-update-\(UUID().uuidString)")
    let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let window: NSWindow
    let file: ExtensionFile
    let host: ExtensionHost
    private var tabs: [TabID: BrowserContent] = [:]
    private var commands: [(CommandID, [String: String])] = []
    private var workspace = Workspace()
    private var restored: [ClosedPage] = []
    var server: LoopbackServer?

    init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        file = ExtensionFile(folder: root.appending(path: "extensions"))
        // Storage outlives an unloaded context only in a persistent controller.
        host = ExtensionHost(file: file, configuration: .init(identifier: Self.controller), store: Self.store)
        host.bridge.content = { [weak self] in self?.tabs[$0] }
        host.bridge.perform = { [weak self] descriptor, arguments in self?.perform(descriptor, arguments) }
        host.bridge.place = { [weak self] in self?.workspace.place(of: $0) }
        host.bridge.restore = { [weak self] in self?.restored.append($0) }
    }

    /// Records each command and closes a tab as the window does, since WebKit runs the old background script while an old page lives.
    private func perform(_ descriptor: CommandDescriptor, _ arguments: [String: String]) {
        commands.append((descriptor.id, arguments))
        guard descriptor.id == CommandDescriptor.closeTerminal.id, let tab = arguments["terminal"].flatMap(Int.init).map(TabID.init),
              let content = tabs.removeValue(forKey: tab) else { return }
        workspace.detach(tab)
        content.end()
        content.view.removeFromSuperview()
        host.bridge.sync(.init(tabs: tabs.keys.sorted(), active: tabs.keys.max()))
    }

    isolated deinit {
        server?.stop()
        host.popup?.popover?.close()
        tabs.values.forEach { $0.end() }
        host.controller.extensionContexts.forEach { try? host.controller.unload($0) }
        try? FileManager.default.removeItem(at: root)
    }

    var entry: InstalledExtension? {
        file.load().extensions.first { $0.id == id }
    }

    private var badge: String? {
        host.buttons(for: nil).first?.badge
    }

    func folder(_ version: String, background: String = ExtensionUpdateTests.first, change: [String: Any] = [:]) throws -> URL {
        let folder = root.appending(path: "probe-\(version)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest: [String: Any] = [
            "manifest_version": 3, "name": "Update Probe", "version": version, "permissions": ["storage"], "options_page": "options.html",
            "background": ["service_worker": "background.js"], "action": ["default_title": "Probe", "default_popup": "popup.html"],
        ]
        try JSONSerialization.data(withJSONObject: manifest.merging(change) { $1 }).write(to: folder.appending(path: "manifest.json"))
        let files = ["background.js": background, "options.html": "<title>Options</title>", "popup.html": "<title>Popup</title>", "content.js": ""]
        for (name, text) in files {
            try Data(text.utf8).write(to: folder.appending(path: name))
        }
        return folder
    }

    /// A package as the store sends it: the CRX header from the fixtures, then a ZIP of the folder.
    func crx(_ folder: URL) throws -> Data {
        let zip = folder.appendingPathExtension("zip")
        let ditto = try Process.run(URL(fileURLWithPath: "/usr/bin/ditto"), arguments: ["-c", "-k", folder.path, zip.path])
        ditto.waitUntilExit()
        let header = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures/crx3-header.bin")
        return try Data(contentsOf: header) + Data(contentsOf: zip)
    }

    func offer(_ package: Data, as version: String) async throws {
        let id = id
        let hash = SHA256.hash(data: package).map { String(format: "%02x", $0) }.joined()
        let server = try await LoopbackServer(identity: TestTLS.identity()) { base in
            let reply = """
            <gupdate xmlns="http://www.google.com/update2/response" protocol="2.0"><app appid="\(id)" status="ok">\
            <updatecheck codebase="\(base.appending(path: "p.crx").absoluteString)" size="\(package.count)" \
            hash_sha256="\(hash)" status="ok" version="\(version)"/></app></gupdate>
            """
            return [
                "/service": .init(headers: ["Content-Type": "text/xml"], body: reply),
                "/p.crx": .init(headers: ["Content-Type": "application/x-chrome-extension"], body: "", data: package),
            ]
        }
        self.server = server
        host.downloads = StoreDownloads(service: server.url("/service"), session: TestTLS.session, allows: { $0 == "127.0.0.1" })
    }

    func installFirst() async throws {
        try await host.install(from: folder("1.0"), id: id, origin: .store)
        #expect(await eventually { self.badge == "1" })
    }

    @discardableResult
    private func open(_ location: String) throws -> TabID {
        let tab = TabID(rawValue: (tabs.keys.map(\.rawValue).max() ?? 0) + 1)
        let content = try BrowserKind(store: host.store, host: host).content(at: location) {}
        content.attach(as: tab) { _, _ in }
        tabs[tab] = content
        workspace.attach(tab, to: .scratchpad)
        host.bridge.sync(.init(tabs: tabs.keys.sorted(), active: tab))
        content.view.frame = window.contentView!.bounds
        window.contentView!.addSubview(content.view)
        content.view.layoutSubtreeIfNeeded()
        return tab
    }

    func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 750 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    @Test("Catches: an update that loses the extension's storage or grants, or leaves its open pages on the old package or away from their place")
    func anUpdateWithTheSameGrantsRunsInPlace() async throws {
        try await installFirst()
        let options = try host.optionsPage(of: id)
        let page = try open(options.absoluteString)
        let place = try #require(workspace.place(of: page))
        try await offer(crx(folder("2.0", background: Self.second)), as: "2.0")

        try await host.update(ExtensionUpdateRequest(arguments: [:]))

        #expect(entry?.version == "2.0")
        #expect(entry?.enabled == true)
        #expect(entry?.permissions == ["storage"])
        #expect(await eventually { self.badge == "from-1.0" }, "badge \(badge ?? "none")")
        #expect(commands.filter { $0.0 == CommandDescriptor.closeTerminal.id }.map(\.1) == [["terminal": String(page.rawValue), "force": "true"]])
        #expect(restored == [ClosedPage(location: options.absoluteString, place: place)])
        #expect(!commands.contains { $0.0 == CommandDescriptor.openBrowser.id })
    }

    @Test("Catches: two pages of one extension in a pane that come back with the later one selected, not the one the user viewed")
    func theViewedPageOfTwoStaysSelected() async throws {
        try await installFirst()
        let options = try host.optionsPage(of: id).absoluteString
        let popup = options.replacingOccurrences(of: "options.html", with: "popup.html")
        let viewed = try open(options)
        try open(popup)
        try workspace.selectTerminal(viewed)
        try await offer(crx(folder("2.0", background: Self.second)), as: "2.0")

        try await host.update(ExtensionUpdateRequest(arguments: [:]))

        #expect(restored.map(\.location) == [options, popup])
        #expect(restored.map { $0.place?.isSelected } == [true, false])
    }

    @Test("Catches: the popup of the old package left on screen after an update, where nothing answers it any more")
    func anUpdateClosesTheShownPopup() async throws {
        try await installFirst()
        let tab = try open("about:blank")
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        try host.performAction(id, in: tab)
        #expect(await eventually { self.host.popup?.snapshot != nil })
        try await offer(crx(folder("2.0", background: Self.second)), as: "2.0")

        try await host.update(ExtensionUpdateRequest(arguments: [:]))

        #expect(entry?.version == "2.0")
        #expect(await eventually { self.host.popup?.snapshot == nil })
        #expect(await eventually { self.badge == "from-1.0" }, "badge \(badge ?? "none")")
    }

    @Test("Catches: an update that gains a permission, a site or a content-script match installed silently with the old grants", arguments: [
        "permission", "site", "match",
    ])
    func anUpdateThatAsksForMoreWaitsForApproval(change: String) async throws {
        let site = "https://kelpie.example/*"
        let (more, added): ([String: Any], String) = switch change {
        case "permission": (["permissions": ["storage", "tabs"]], "tabs")
        case "site": (["host_permissions": [site]], site)
        default: (["content_scripts": [["matches": [site], "js": ["content.js"]]]], site)
        }
        try await installFirst()
        try await offer(crx(folder("2.0", change: more)), as: "2.0")

        try await host.update(ExtensionUpdateRequest(arguments: [:]))

        #expect(entry?.version == "1.0")
        #expect(entry?.enabled == false)
        #expect(entry?.pendingUpdate == .init(version: "2.0", added: [added]))
        #expect(!host.isLoaded(id))
        #expect(host.snapshots().first?.update?.added == [added])

        try await host.update(ExtensionUpdateRequest(arguments: ["extension": id, "grant": "all"]))

        #expect(entry?.version == "2.0")
        #expect(entry?.pendingUpdate == nil)
        #expect(entry.map { $0.permissions + $0.sites }?.contains(added) == true)
        #expect(host.isLoaded(id))
    }

    @Test("Catches: a broken package or one of another version than the check named replacing the version that works", arguments: [
        "unreadable", "otherVersion",
    ])
    func aPackageThatDoesNotLoadKeepsTheOldVersion(problem: String) async throws {
        try await installFirst()
        let broken = try folder(problem == "otherVersion" ? "3.0" : "2.0")
        if problem == "unreadable" { try Data("{".utf8).write(to: broken.appending(path: "manifest.json")) }
        try await offer(crx(broken), as: "2.0")

        try await host.update(ExtensionUpdateRequest(arguments: [:]))

        #expect(entry?.version == "1.0")
        #expect(entry?.enabled == true)
        #expect(host.isLoaded(id))
        #expect(file.package(id: id, version: "2.0") == nil)
        #expect(file.load().lastChecked != nil)
    }

    @Test("Catches: a downgrade installed, or the same version with another package installed over the one in use", arguments: ["0.9", "1.0"])
    func anOlderOrTheSameVersionIsIgnored(version: String) async throws {
        try await installFirst()
        try await offer(crx(folder(version, background: Self.second)), as: version)

        try await host.checkForUpdates(now: now)

        #expect(file.load().lastChecked == now)
        #expect(entry?.version == "1.0")
        #expect(file.package(id: id, version: "1.0")?.lastPathComponent == "1.0")
        #expect(badge == "1")
    }

    @Test("Catches: a check on every launch or every hour, or a check that never comes back after a day")
    func aCheckWithinADayLeavesTheStoreAlone() async throws {
        try await installFirst()
        var list = file.load()
        list.lastChecked = now.addingTimeInterval(-23 * 3600)
        try file.save(list)
        try await offer(crx(folder("2.0", background: Self.second)), as: "2.0")

        try await host.checkForUpdates(now: now)

        #expect(entry?.version == "1.0")
        #expect(file.load().lastChecked == now.addingTimeInterval(-23 * 3600))

        try await host.checkForUpdates(now: now.addingTimeInterval(3600))

        #expect(entry?.version == "2.0")
        #expect(file.load().lastChecked == now.addingTimeInterval(3600))
    }

    @Test("Catches: a folder the user installed replaced by a store package that shares its id")
    func aFolderIsNeverChecked() async throws {
        let source = try folder("1.0")
        try await host.install(from: source, id: id, origin: .file(path: source.path))
        try await offer(crx(folder("2.0", background: Self.second)), as: "2.0")

        try await host.update(ExtensionUpdateRequest(arguments: [:]))

        #expect(entry?.version == "1.0")
        #expect(file.load().lastChecked == nil)
    }
}
