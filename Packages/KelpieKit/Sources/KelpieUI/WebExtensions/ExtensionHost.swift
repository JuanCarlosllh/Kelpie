import Foundation
import KelpieCore
import WebKit

public enum ExtensionHostError: Error, Equatable, CustomStringConvertible {
    case unknown
    case noVersion
    case noPackage
    case oneWindow
    case noWindow
    case notLoaded
    case noOptions

    public var description: String {
        switch self {
        case .unknown: "no installed extension has that id"
        case .noVersion: "the extension's manifest has no version"
        case .noPackage: "the extension's package is gone, install it again"
        case .oneWindow: "Kelpie has one window, so an extension cannot open another"
        case .noWindow: "the window is not ready for extensions yet"
        case .notLoaded: "the extension is not running, so its pages cannot open"
        case .noOptions: "the extension has no options page"
        }
    }
}

/// The one extension controller of a checkout. WebKit saves no grants, so every load gives back the ones the list keeps.
@MainActor
public final class ExtensionHost: NSObject {
    let controller: WKWebExtensionController
    let store: WKWebsiteDataStore
    let bridge: ExtensionBridge
    private let file: any ExtensionStoring
    private(set) var installed = InstalledExtensions()
    private var contexts: [String: WKWebExtensionContext] = [:]

    public convenience init(file: any ExtensionStoring, browserStore: UUID) {
        self.init(file: file, configuration: .init(identifier: browserStore), store: WKWebsiteDataStore(forIdentifier: browserStore))
    }

    init(file: any ExtensionStoring, configuration: WKWebExtensionController.Configuration, store: WKWebsiteDataStore) {
        configuration.defaultWebsiteDataStore = store
        configuration.webViewConfiguration = BrowserContent.configuration(store: store)
        controller = WKWebExtensionController(configuration: configuration)
        bridge = ExtensionBridge(controller: controller)
        self.store = store
        self.file = file
        super.init()
        controller.delegate = self
    }

    /// Runs before tabs restore, so a restored page gets its content scripts on its first load.
    public func loadAll() async {
        installed = file.reconcile()
        for entry in installed.extensions where entry.enabled {
            do {
                try await loadSaved(entry)
            } catch {
                Log.extensions.error("extension \(entry.id, privacy: .public) not loaded: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Grants every permission and site the extension asks for, as Chrome does at install.
    @discardableResult
    func install(from source: URL, id: String, origin: InstalledExtension.Source) async throws -> InstalledExtension {
        guard let version = try await WKWebExtension(resourceBaseURL: source).version else { throw ExtensionHostError.noVersion }
        let file = file
        let copied = try await Task.detached { try file.copyPackage(from: source, id: id, version: version) }.value
        let webExtension = try await WKWebExtension(resourceBaseURL: copied)
        let entry = InstalledExtension(
            id: id, name: webExtension.displayName ?? id, version: version, source: origin,
            permissions: webExtension.requestedPermissions.map(\.rawValue).sorted(),
            sites: webExtension.allRequestedMatchPatterns.subtracting(webExtension.optionalPermissionMatchPatterns).map(\.string).sorted(),
        )
        let previous = file.load()
        try commit { $0.extensions.removeAll { $0.id == id }; $0.extensions.append(entry) }
        await bridge.closePages(of: id)
        unload(id)
        do {
            try load(entry, from: webExtension)
        } catch {
            do {
                try commit { $0 = previous }
                if let old = previous.extensions.first(where: { $0.id == id && $0.enabled }) { try await loadSaved(old) }
            } catch let rollback {
                Log.extensions.error("extension \(id, privacy: .public) not rolled back: \(String(describing: rollback), privacy: .public)")
            }
            throw error
        }
        return entry
    }

    /// The list changes only once WebKit has taken the change, so it never shows an extension on that is not running.
    func setEnabled(_ id: String, _ enabled: Bool) async throws {
        guard let entry = file.load().extensions.first(where: { $0.id == id }) else { throw ExtensionHostError.unknown }
        let loads = enabled && contexts[id] == nil
        if loads {
            try await loadSaved(entry)
        }
        do {
            try commit { list in
                if let index = list.extensions.firstIndex(where: { $0.id == id }) { list.extensions[index].enabled = enabled }
            }
        } catch {
            if loads { unload(id) }
            throw error
        }
        if !enabled {
            await bridge.closePages(of: id)
            unload(id)
        }
    }

    /// Deletes the extension's storage too, so a later install of the same id starts empty. Nothing goes before the list is saved.
    func remove(_ id: String) async throws {
        guard file.load().extensions.contains(where: { $0.id == id }) else { throw ExtensionHostError.unknown }
        try commit { $0.extensions.removeAll { $0.id == id } }
        let types = WKWebExtensionController.allExtensionDataTypes
        let records = await controller.dataRecords(ofTypes: types).filter { $0.uniqueIdentifier == id }
        await bridge.closePages(of: id)
        unload(id)
        await controller.removeData(ofTypes: types, from: records)
        file.removePackages(of: id)
    }

    /// Edits the saved list, not the one read at launch, so a change before `loadAll` keeps every other entry.
    private func commit(_ change: (inout InstalledExtensions) -> Void) throws {
        var next = file.load()
        change(&next)
        try file.save(next)
        installed = next
    }

    func isEnabled(_ id: String) -> Bool {
        file.load().extensions.contains { $0.id == id && $0.enabled }
    }

    func isLoaded(_ id: String) -> Bool {
        contexts[id] != nil
    }

    func configuration(forPage url: URL) -> WKWebViewConfiguration? {
        ExtensionPage.id(of: url).flatMap { contexts[$0]?.webViewConfiguration }
    }

    func optionsPage(of id: String) throws -> URL {
        guard let context = contexts[id] else { throw ExtensionHostError.notLoaded }
        guard let page = context.optionsPageURL else { throw ExtensionHostError.noOptions }
        return page
    }

    func errors(of id: String) -> [any Error] {
        contexts[id]?.errors ?? []
    }

    private func loadSaved(_ entry: InstalledExtension) async throws {
        guard let package = file.package(id: entry.id, version: entry.version) else { throw ExtensionHostError.noPackage }
        try await load(entry, from: WKWebExtension(resourceBaseURL: package))
    }

    private func load(_ entry: InstalledExtension, from webExtension: WKWebExtension) throws {
        let context = WKWebExtensionContext(for: webExtension)
        context.uniqueIdentifier = entry.id
        if let base = URL(string: "webkit-extension://\(entry.id)/") { context.baseURL = base }
        for permission in entry.permissions {
            context.setPermissionStatus(.grantedExplicitly, for: WKWebExtension.Permission(rawValue: permission))
        }
        for site in entry.sites {
            try context.setPermissionStatus(.grantedExplicitly, for: WKWebExtension.MatchPattern(string: site))
        }
        try controller.load(context)
        contexts[entry.id] = context
    }

    private func unload(_ id: String) {
        guard let context = contexts.removeValue(forKey: id) else { return }
        do {
            try controller.unload(context)
        } catch {
            Log.extensions.error("extension \(id, privacy: .public) not unloaded: \(String(describing: error), privacy: .public)")
        }
    }
}

extension ExtensionHost: WKWebExtensionControllerDelegate {
    public func webExtensionController(
        _: WKWebExtensionController, openOptionsPageFor context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void,
    ) {
        Task {
            do {
                guard let perform = bridge.perform else { throw ExtensionHostError.noWindow }
                try await perform(.openExtensionOptions, ["extension": context.uniqueIdentifier])
                completionHandler(nil)
            } catch {
                completionHandler(error)
            }
        }
    }

    public func webExtensionController(_: WKWebExtensionController, openWindowsFor _: WKWebExtensionContext) -> [any WKWebExtensionWindow] {
        [bridge.window]
    }

    public func webExtensionController(_: WKWebExtensionController, focusedWindowFor _: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        bridge.window
    }

    public func webExtensionController(
        _: WKWebExtensionController, openNewTabUsing configuration: WKWebExtension.TabConfiguration, for _: WKWebExtensionContext,
        completionHandler: @escaping ((any WKWebExtensionTab)?, (any Error)?) -> Void,
    ) {
        Task {
            do {
                try await completionHandler(bridge.openTab(configuration), nil)
            } catch {
                completionHandler(nil, error)
            }
        }
    }

    public func webExtensionController(
        _: WKWebExtensionController, openNewWindowUsing _: WKWebExtension.WindowConfiguration, for _: WKWebExtensionContext,
        completionHandler: @escaping ((any WKWebExtensionWindow)?, (any Error)?) -> Void,
    ) {
        completionHandler(nil, ExtensionHostError.oneWindow)
    }

    /// Install granted what the extension asked for, and Kelpie has no prompt for more at run time.
    public func webExtensionController(
        _: WKWebExtensionController, promptForPermissions _: Set<WKWebExtension.Permission>, in _: (any WKWebExtensionTab)?,
        for context: WKWebExtensionContext, completionHandler: @escaping (Set<WKWebExtension.Permission>, Date?) -> Void,
    ) {
        Log.extensions.info("extension \(context.uniqueIdentifier, privacy: .public) asked for more permissions, denied")
        completionHandler([], nil)
    }

    public func webExtensionController(
        _: WKWebExtensionController, promptForPermissionToAccess _: Set<URL>, in _: (any WKWebExtensionTab)?,
        for context: WKWebExtensionContext, completionHandler: @escaping (Set<URL>, Date?) -> Void,
    ) {
        Log.extensions.info("extension \(context.uniqueIdentifier, privacy: .public) asked for more sites, denied")
        completionHandler([], nil)
    }

    public func webExtensionController(
        _: WKWebExtensionController, promptForPermissionMatchPatterns _: Set<WKWebExtension.MatchPattern>, in _: (any WKWebExtensionTab)?,
        for context: WKWebExtensionContext, completionHandler: @escaping (Set<WKWebExtension.MatchPattern>, Date?) -> Void,
    ) {
        Log.extensions.info("extension \(context.uniqueIdentifier, privacy: .public) asked for more sites, denied")
        completionHandler([], nil)
    }
}
