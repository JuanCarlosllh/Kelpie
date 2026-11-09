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
    case busy
    case noPopup
    case noUpdate
    case versionChanged
    case actionDisabled
    case changed

    public var description: String {
        switch self {
        case .unknown: "no installed extension has that id"
        case .noVersion: "the extension's manifest has no version"
        case .noPackage: "the extension's package is gone, install it again"
        case .oneWindow: "Kelpie has one window, so an extension cannot open another"
        case .noWindow: "the window is not ready for extensions yet"
        case .notLoaded: "the extension is not running, so its pages cannot open"
        case .noOptions: "the extension has no options page"
        case .busy: "the extension is already being installed"
        case .noPopup: "the extension's button has no popup"
        case .noUpdate: "the extension has no update waiting for approval"
        case .versionChanged: "the Chrome Web Store now serves another version than the one reviewed, so review it again"
        case .actionDisabled: "the extension turned its button off for that tab"
        case .changed: "the extension changed while its update was installing, so the update stopped"
        }
    }
}

/// The one extension controller of a checkout. WebKit saves no grants, so every load gives back the ones the list keeps.
@MainActor
public final class ExtensionHost: NSObject {
    let controller: WKWebExtensionController
    let store: WKWebsiteDataStore
    let bridge: ExtensionBridge
    let file: any ExtensionStoring
    private(set) var installed = InstalledExtensions()
    private(set) var contexts: [String: WKWebExtensionContext] = [:]
    var downloads = StoreDownloads()
    var installing: Set<String> = []
    var popup: ShownPopup?
    var updates: Task<Void, Never>?
    /// Why a saved extension did not load, for `state`, until a load of it succeeds.
    var loadFailures: [String: String] = [:]
    var restarts: [String: Int] = [:]
    private var errorObserver: (any NSObjectProtocol)?
    public var onChange: (([ExtensionSnapshot]) -> Void)?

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
        let errors = WKWebExtensionContext.errorsDidUpdateNotification
        errorObserver = NotificationCenter.default.addObserver(forName: errors, object: nil, queue: .main) { [weak self] note in
            let context = note.object.map { ObjectIdentifier($0 as AnyObject) }
            MainActor.assumeIsolated { self?.restartIfBackgroundFailed(context) }
        }
    }

    isolated deinit {
        errorObserver.map(NotificationCenter.default.removeObserver)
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
        changed()
    }

    /// Grants every permission and site the extension asks for, as Chrome does at install.
    /// An update passes the entry it started from, so a remove or a disable while it downloaded is not undone.
    @discardableResult
    func install(
        from source: URL, id: String, origin: InstalledExtension.Source, expecting: String? = nil, replacing: InstalledExtension? = nil,
    ) async throws -> InstalledExtension {
        guard let version = try await WKWebExtension(resourceBaseURL: source).version else { throw ExtensionHostError.noVersion }
        guard expecting == nil || expecting == version else { throw ExtensionHostError.versionChanged }
        restarts[id] = nil
        let file = file
        let copied = try await Task.detached { try file.copyPackage(from: source, id: id, version: version) }.value
        let webExtension = try await WKWebExtension(resourceBaseURL: copied)
        let review = ExtensionReview(webExtension)
        let entry = InstalledExtension(
            id: id, name: webExtension.displayName ?? id, version: version, source: origin, permissions: review.permissions, sites: review.sites,
        )
        let previous = file.load()
        if let replacing, previous.extensions.first(where: { $0.id == id }) != replacing { throw stopped(id) }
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
        restarts[id] = nil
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
    /// Headers read the list for Add to Kelpie, so each change redraws them, also for an extension that is not running.
    func commit(_ change: (inout InstalledExtensions) -> Void) throws {
        var next = file.load()
        change(&next)
        try file.save(next)
        installed = next
        changed()
    }

    /// The headers and the settings follow the list and the running contexts, so every change of either redraws both.
    func changed() {
        bridge.refreshHeaders()
        onChange?(snapshots())
    }

    /// An update that stops for a remove takes its copied package with it, as the remove took the others.
    func stopped(_ id: String) -> ExtensionHostError {
        if !file.load().extensions.contains(where: { $0.id == id }) { file.removePackages(of: id) }
        return .changed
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

    /// Every load of a saved extension, at launch, on enable or in a rollback, keeps its failure for `state`.
    func loadSaved(_ entry: InstalledExtension) async throws {
        do {
            guard let package = file.package(id: entry.id, version: entry.version) else { throw ExtensionHostError.noPackage }
            try await load(entry, from: WKWebExtension(resourceBaseURL: package))
        } catch {
            loadFailures[entry.id] = (error as? ExtensionHostError)?.description ?? error.localizedDescription
            throw error
        }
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
        loadFailures[entry.id] = nil
        changed()
    }

    /// A stopped extension has no load failure to report, whether or not it ran.
    func unload(_ id: String) {
        loadFailures[id] = nil
        guard let context = contexts.removeValue(forKey: id) else { return }
        if popup?.extension == id { popup?.close() }
        do {
            try controller.unload(context)
        } catch {
            Log.extensions.error("extension \(id, privacy: .public) not unloaded: \(String(describing: error), privacy: .public)")
        }
        changed()
    }
}
