import AppKit
import Foundation
import KelpieCore
import KelpieStore
@testable import KelpieUI
import Testing
import WebKit

/// The settings only show values here, so these sinks take what the model applies and keep nothing.
@MainActor
private final class Sinks: TerminalConfiguring, FileListConfiguring, ReviewConfiguring, EditorConfiguring, MarkdownConfiguring {
    func apply(_: SettingValues) throws(TerminalError) {}
    func inherited(_: SettingKey) -> InheritedSetting { InheritedSetting(value: nil, isFromGhosttyConfig: false) }
    func apply(_: FileVisibility) {}
    func apply(_: DiffLayout) {}
    func apply(_: DiffOptions) {}
    func apply(_: EditorSettings) {}
    func apply(_: MarkdownWidth) {}
}

/// The Extensions section of the settings, fed by a real host and running its controls through a registry.
@MainActor
final class ExtensionSettingsTests {
    private static let store = WKWebsiteDataStore(forIdentifier: UUID(uuidString: "6B656C70-6965-4000-8000-746573740001")!)
    private let id = String((0 ..< 32).map { _ in "abcdefghijklmnop".randomElement() ?? "a" })
    private let root = FileManager.default.temporaryDirectory.appending(path: "kelpie-extension-settings-\(UUID().uuidString)")
    private let sinks = Sinks()
    private let host: ExtensionHost
    private let model: SettingsModel
    private var ran: [(CommandID, [String: String])] = []
    private var asked: [CloseText] = []

    init() {
        host = ExtensionHost(file: ExtensionFile(folder: root.appending(path: "extensions")), configuration: .nonPersistent(), store: Self.store)
        let settings = SettingsFile(url: root.appending(path: "settings.json"))
        model = SettingsModel(
            values: settings.load(), store: settings, terminal: sinks, files: sinks, reviews: sinks, editors: sinks, readers: sinks,
            icons: ShownIcons(), secrets: KeptSecrets(), jira: ShownJira(),
        )
    }

    isolated deinit {
        host.controller.extensionContexts.forEach { try? host.controller.unload($0) }
        try? FileManager.default.removeItem(at: root)
    }

    private func install() async throws {
        let source = root.appending(path: "probe")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let manifest = """
        {"manifest_version": 3, "name": "Settings Probe", "version": "1.2", "permissions": ["storage"],
         "action": {}, "background": {"service_worker": "background.js"}}
        """
        try Data(manifest.utf8).write(to: source.appending(path: "manifest.json"))
        try Data("browser.action.setBadgeText({ text: '3' });".utf8).write(to: source.appending(path: "background.js"))
        try await host.install(from: source, id: id, origin: .store)
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 750 where !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    @Test("Catches: a section that shows the list read at launch, so an install, a disable or a remove never reaches it")
    func theSectionFollowsTheHost() async throws {
        host.onChange = { [model] in model.extensions = $0 }

        try await install()
        #expect(model.extensions.map { [$0.id, $0.name, $0.version] } == [[id, "Settings Probe", "1.2"]])
        #expect(model.extensions.first?.loaded == true)
        #expect(await eventually { self.host.snapshots().first?.badge == "3" })

        try await host.setEnabled(id, false)
        #expect(model.extensions.first?.enabled == false)
        #expect(model.extensions.first?.loaded == false)
        #expect(host.snapshots().first?.badge == nil)

        try await host.remove(id)
        #expect(model.extensions.isEmpty)
    }

    @Test("Catches: a control that runs another command than the puzzle menu, or sends arguments its command refuses")
    func eachControlRunsItsCommand() async throws {
        let registry = CommandRegistry()
        for descriptor in [CommandDescriptor.enableExtension, .openExtensionOptions, .removeExtension, .updateExtensions] {
            registry.register(descriptor) { [weak self] arguments in self?.ran.append((descriptor.id, arguments)) }
        }
        let window = SettingsWindow(model: model, registry: registry)
        model.confirm = { [weak self] text in
            self?.asked.append(text)
            return true
        }

        model.setExtension(id, enabled: false)
        model.openOptions(of: id)
        model.removeExtension(id)
        model.approveUpdate(of: id)
        model.checkForUpdates()

        #expect(await eventually { self.ran.count == 5 })
        #expect(asked == [.extensionRemoval("extension")])
        let sent = Dictionary(grouping: ran, by: \.0).mapValues { $0.map(\.1) }
        let off = try ExtensionTargetRequest(arguments: #require(sent[CommandDescriptor.enableExtension.id]?.first), takesEnabled: true)
        #expect(off.id == id && !off.enabled)
        #expect(try ExtensionOptionsRequest(arguments: #require(sent[CommandDescriptor.openExtensionOptions.id]?.first)).id == id)
        #expect(try ExtensionTargetRequest(arguments: #require(sent[CommandDescriptor.removeExtension.id]?.first)).id == id)
        let updates = try (sent[CommandDescriptor.updateExtensions.id] ?? []).map { try ExtensionUpdateRequest(arguments: $0).approve }
        #expect(Set(updates) == [id, nil])
        _ = window
    }

    @Test("Catches: a failed control of the Extensions section that only logs, shows a raw Foundation dump, or stays after the next control works")
    func aFailedControlSaysWhy() async throws {
        let registry = CommandRegistry()
        registry.register(.enableExtension) { [host] arguments in
            let request = try ExtensionTargetRequest(arguments: arguments, takesEnabled: true)
            try await host.setEnabled(request.id, request.enabled)
        }
        registry.register(.updateExtensions) { [host] arguments in try await host.update(ExtensionUpdateRequest(arguments: arguments)) }
        let window = SettingsWindow(model: model, registry: registry)
        try await install()
        let closed = try #require(URL(string: "https://127.0.0.1:9/service"))
        host.downloads = StoreDownloads(service: closed, session: URLSession(configuration: .ephemeral), allows: { $0 == "127.0.0.1" })

        model.approveUpdate(of: id)
        #expect(await eventually { self.model.extensionFailures[self.id] == ExtensionHostError.noUpdate.description })
        model.checkForUpdates()
        #expect(await eventually { self.model.updateCheckFailure != nil })
        let shown = try #require(model.updateCheckFailure)
        #expect(!shown.contains("UserInfo") && !shown.contains("Error Domain"), "shown: \(shown)")

        model.setExtension(id, enabled: false)
        #expect(await eventually { self.host.snapshots().first?.enabled == false })
        #expect(model.extensionFailures[id] == nil)
        _ = window
    }

    @Test("Catches: a badge the extension cleared that state still reports, or a shown badge that state leaves out")
    func stateCarriesTheBadgeOnlyWhileTheButtonShowsOne() async throws {
        let source = root.appending(path: "clearing")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let manifest = #"{"manifest_version": 3, "name": "Clearing", "version": "1.0", "action": {}, "background": {"service_worker": "background.js"}}"#
        try Data(manifest.utf8).write(to: source.appending(path: "manifest.json"))
        let worker = "browser.action.setBadgeText({ text: '3' }); setTimeout(() => browser.action.setBadgeText({ text: '' }), 1500);"
        try Data(worker.utf8).write(to: source.appending(path: "background.js"))
        try await host.install(from: source, id: id, origin: .store)

        func keys() throws -> Set<String> {
            let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(#require(host.snapshots().first)))
            return Set((json as? [String: Any])?.keys.map(\.self) ?? [])
        }
        #expect(await eventually { self.host.snapshots().first?.badge == "3" })
        #expect(try keys().contains("badge"))
        #expect(await eventually { self.host.snapshots().first?.badge == nil })
        #expect(try !keys().contains("badge"))
    }
}

@MainActor
struct ExtensionListFeedTests {
    private let folderID = "abcdefghijklmnopabcdefghijklmnop"

    private func root() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "feed-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func fixture(in root: URL, name: String, permissions: [String] = ["storage"]) throws -> URL {
        let folder = root.appending(path: name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let list = permissions.map { "\"\($0)\"" }.joined(separator: ",")
        let manifest = #"{"manifest_version":3,"name":"\#(name)","version":"1.0","permissions":[\#(list)],"action":{"default_title":"\#(name)"}}"#
        try manifest.write(to: folder.appending(path: "manifest.json"), atomically: true, encoding: .utf8)
        return folder
    }

    private func host(_ file: ExtensionFile) -> ExtensionHost {
        ExtensionHost(file: file, configuration: .nonPersistent(), store: .nonPersistent())
    }

    @Test("Catches: a command that changes the list or the running state without the Settings list hearing of it")
    func theSettingsListEndsEveryCommandAsTheHostReportsIt() async throws {
        let base = try root()
        defer { try? FileManager.default.removeItem(at: base) }
        let file = ExtensionFile(folder: base.appending(path: "store"))
        let host = host(file)
        var last: [ExtensionSnapshot] = []
        host.onChange = { last = $0 }
        let source = try fixture(in: base, name: "Feed")
        let id = ExtensionID.forFolder(at: source.path)

        try await host.install(from: source, id: id, origin: .file(path: source.path))
        #expect(last.map(\.id) == [id] && last.first?.enabled == true && last.first?.loaded == true)

        try await host.setEnabled(id, false)
        #expect(last.first?.enabled == false && last.first?.loaded == false)

        try await host.setEnabled(id, true)
        #expect(last.first?.enabled == true && last.first?.loaded == true)

        try await host.remove(id)
        #expect(last.isEmpty)
        #expect(host.snapshots().isEmpty)
    }

    @Test("Catches: the Settings list staying empty after launch because loadAll never reports the saved extensions")
    func loadAllReportsEnabledDisabledAndWaitingExtensions() async throws {
        let base = try root()
        defer { try? FileManager.default.removeItem(at: base) }
        let file = ExtensionFile(folder: base.appending(path: "store"))
        let first = host(file)
        let one = try fixture(in: base, name: "One")
        let two = try fixture(in: base, name: "Two")
        let oneID = ExtensionID.forFolder(at: one.path)
        let twoID = ExtensionID.forFolder(at: two.path)
        try await first.install(from: one, id: oneID, origin: .file(path: one.path))
        try await first.install(from: two, id: twoID, origin: .file(path: two.path))
        try await first.setEnabled(twoID, false)
        _ = try file.copyPackage(from: two, id: twoID, version: "2.0")
        var list = file.load()
        let index = try #require(list.extensions.firstIndex { $0.id == twoID })
        list.extensions[index].pendingUpdate = .init(version: "2.0", added: ["tabs"])
        try file.save(list)

        let relaunched = host(file)
        var heard: [[ExtensionSnapshot]] = []
        relaunched.onChange = { heard.append($0) }
        await relaunched.loadAll()

        let last = try #require(heard.last)
        #expect(last.first { $0.id == oneID }?.loaded == true)
        let waiting = try #require(last.first { $0.id == twoID })
        #expect(waiting.enabled == false && waiting.loaded == false && waiting.update?.added == ["tabs"])
    }

    @Test("Catches: an empty launch that never tells the Settings list, which then keeps rows of a previous host")
    func loadAllReportsAnEmptyList() async throws {
        let base = try root()
        defer { try? FileManager.default.removeItem(at: base) }
        let relaunched = host(ExtensionFile(folder: base.appending(path: "store")))
        var heard = 0
        relaunched.onChange = { _ in heard += 1 }
        await relaunched.loadAll()
        #expect(heard >= 1)
    }

    @Test("Catches: turning off or removing an extension leaving its button's popup on screen, or closing another extension's popup")
    func stoppingAnExtensionClosesOnlyItsOwnPopup() async throws {
        _ = NSApplication.shared
        let base = try root()
        defer { try? FileManager.default.removeItem(at: base) }
        let host = host(ExtensionFile(folder: base.appending(path: "store")))
        let one = try fixture(in: base, name: "One")
        let two = try fixture(in: base, name: "Two")
        let oneID = ExtensionID.forFolder(at: one.path)
        let twoID = ExtensionID.forFolder(at: two.path)
        try await host.install(from: one, id: oneID, origin: .file(path: one.path))
        try await host.install(from: two, id: twoID, origin: .file(path: two.path))

        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        let popover = NSPopover()
        popover.animates = false
        popover.contentViewController = NSViewController()
        popover.contentViewController?.view = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        let anchor = try #require(window.contentView)
        popover.show(relativeTo: NSRect(x: 10, y: 10, width: 20, height: 20), of: anchor, preferredEdge: .maxY)
        defer { popover.close(); window.close() }
        host.popup = ShownPopup(extension: oneID, terminal: TabID(rawValue: 1), popover: popover, action: nil)
        #expect(host.popup?.snapshot != nil)

        try await host.setEnabled(twoID, false)
        #expect(host.popup?.snapshot?.extension == oneID)

        try await host.setEnabled(oneID, false)
        #expect(host.popup?.snapshot == nil)
    }
}
