import AppKit
import KelpieCore
import WebKit

/// Kelpie's browser tabs as extensions see them: one window, and one adapter per tab for its whole life, so WebKit keeps its tab ids.
@MainActor
final class ExtensionBridge {
    let window = ExtensionWindow()
    private let controller: WKWebExtensionController
    private var adapters: [TabID: ExtensionTab] = [:]
    private(set) var snapshot = ExtensionTabEvents.Snapshot()
    /// Runs a command as its menu item would, and reads a tab's content, both from the main window.
    var perform: ((CommandDescriptor, [String: String]) async throws -> Void)?
    var content: ((TabID) -> BrowserContent?)?
    var pane: ((TabID) -> PaneID?)?
    var place: ((TabID) -> TabPlace?)?
    var restore: ((ClosedPage) throws -> Void)?

    init(controller: WKWebExtensionController) {
        self.controller = controller
        window.bridge = self
    }

    var tabs: [ExtensionTab] {
        snapshot.tabs.compactMap { adapters[$0] }
    }

    var active: ExtensionTab? {
        snapshot.active.flatMap { adapters[$0] }
    }

    func adapter(of id: TabID) -> ExtensionTab? {
        adapters[id]
    }

    func sync(_ next: ExtensionTabEvents.Snapshot) {
        let events = ExtensionTabEvents.events(from: snapshot, to: next)
        let before = adapters
        for id in next.tabs where adapters[id] == nil {
            adapters[id] = ExtensionTab(id: id, bridge: self)
        }
        adapters = adapters.filter { next.tabs.contains($0.key) }
        snapshot = next
        events.forEach { send($0, closing: before) }
    }

    /// A closed tab's adapter is gone from `adapters` by now, so its close goes out with the one it had before.
    private func send(_ event: ExtensionTabEvents.Event, closing before: [TabID: ExtensionTab]) {
        switch event {
        case let .close(id):
            if let tab = before[id] { controller.didCloseTab(tab) }
        case let .open(id):
            if let tab = adapters[id] { controller.didOpenTab(tab) }
        case let .move(id, from):
            if let tab = adapters[id] { controller.didMoveTab(tab, from: from, in: window) }
        case let .update(id, changes):
            if let tab = adapters[id] { controller.didChangeTabProperties(Self.properties(changes), for: tab) }
        case let .activate(id, previous):
            if let tab = id.flatMap({ adapters[$0] }) { controller.didActivateTab(tab, previousActiveTab: previous.flatMap { adapters[$0] }) }
        }
    }

    /// Buttons and badges come from the extensions' actions, so every browser header redraws when one changes.
    func refreshHeaders() {
        snapshot.tabs.forEach { content?($0)?.refreshHeader() }
    }

    /// A page of an extension that stops cannot work, so it closes, as Chrome closes them.
    /// Returns each closed page with its place, so an update can open the pages again on the new package.
    @discardableResult
    func closePages(of id: String) async -> [ClosedPage] {
        // Every place is read before any close, since a close moves the selection of the pane to a page closed next.
        let pages = snapshot.tabs.compactMap { tab in
            content?(tab).map(\.location).flatMap { URL(string: $0).flatMap(ExtensionPage.id(of:)) == id ? (tab, $0, place?(tab)) : nil }
        }
        var closed: [ClosedPage] = []
        for (page, location, shown) in pages {
            do {
                try await perform?(.closeTerminal, ["terminal": String(page.rawValue), "force": "true"])
                closed.append(ClosedPage(location: location, place: shown))
            } catch {
                let reason = String(describing: error)
                Log.extensions.error("page \(page.rawValue, privacy: .public) of \(id, privacy: .public) not closed: \(reason, privacy: .public)")
            }
        }
        return closed
    }

    func reopen(_ pages: [ClosedPage]) {
        for page in pages {
            do {
                try restore?(page)
            } catch {
                let id = URL(string: page.location).flatMap(ExtensionPage.id(of:)) ?? "unknown"
                let pane = page.place.map { String($0.pane.rawValue) } ?? "none"
                let reason = String(describing: error)
                Log.extensions.error("page of \(id, privacy: .public) not opened again in pane \(pane, privacy: .public): \(reason, privacy: .public)")
            }
        }
    }

    /// `tabs.create` opens beside the active tab, as a new tab from its strip would, and gets the tab that command made.
    func openTab(_ configuration: WKWebExtension.TabConfiguration) async throws -> ExtensionTab? {
        guard let perform else { throw ExtensionHostError.noWindow }
        var arguments: [String: String] = [:]
        arguments["url"] = configuration.url?.absoluteString
        arguments["pane"] = snapshot.active.flatMap { pane?($0) }.map { String($0.rawValue) }
        let before = Set(snapshot.tabs)
        try await perform(.openBrowser, arguments)
        return snapshot.tabs.last { !before.contains($0) }.flatMap(adapter(of:))
    }

    private static func properties(_ changes: Set<ExtensionTabEvents.Change>) -> WKWebExtension.TabChangedProperties {
        changes.reduce(into: []) { properties, change in
            switch change {
            case .title: properties.insert(.title)
            case .url: properties.insert(.URL)
            case .loading: properties.insert(.loading)
            }
        }
    }
}

/// Kelpie has one window, so `windows.create` is refused and every tab lives here.
@MainActor
final class ExtensionWindow: NSObject, WKWebExtensionWindow {
    weak var bridge: ExtensionBridge?

    func tabs(for _: WKWebExtensionContext) -> [any WKWebExtensionTab] {
        bridge?.tabs ?? []
    }

    func activeTab(for _: WKWebExtensionContext) -> (any WKWebExtensionTab)? {
        bridge?.active
    }

    func windowType(for _: WKWebExtensionContext) -> WKWebExtension.WindowType {
        .normal
    }

    func windowState(for _: WKWebExtensionContext) -> WKWebExtension.WindowState {
        .normal
    }

    func isPrivate(for _: WKWebExtensionContext) -> Bool {
        false
    }
}

@MainActor
final class ExtensionTab: NSObject, WKWebExtensionTab {
    let id: TabID
    private weak var bridge: ExtensionBridge?

    init(id: TabID, bridge: ExtensionBridge) {
        self.id = id
        self.bridge = bridge
    }

    private var content: BrowserContent? {
        bridge?.content?(id)
    }

    func window(for _: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        bridge?.window
    }

    func indexInWindow(for _: WKWebExtensionContext) -> Int {
        bridge?.snapshot.tabs.firstIndex(of: id) ?? NSNotFound
    }

    func webView(for _: WKWebExtensionContext) -> WKWebView? {
        content?.webView
    }

    func title(for _: WKWebExtensionContext) -> String? {
        content?.title
    }

    func url(for _: WKWebExtensionContext) -> URL? {
        content?.webView.url
    }

    func isLoadingComplete(for _: WKWebExtensionContext) -> Bool {
        content?.isLoading != true
    }

    func isSelected(for _: WKWebExtensionContext) -> Bool {
        bridge?.snapshot.active == id
    }

    func activate(for _: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        run(.selectTerminal, ["terminal": String(id.rawValue)], completionHandler)
    }

    func loadURL(_ url: URL, for _: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        run(.loadBrowser, ["terminal": String(id.rawValue), "url": url.absoluteString], completionHandler)
    }

    func reload(fromOrigin _: Bool, for _: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        run(.reloadBrowser, ["terminal": String(id.rawValue)], completionHandler)
    }

    func goBack(for _: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        run(.browserBack, ["terminal": String(id.rawValue)], completionHandler)
    }

    func goForward(for _: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        run(.browserForward, ["terminal": String(id.rawValue)], completionHandler)
    }

    func close(for _: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        run(.closeTerminal, ["terminal": String(id.rawValue)], completionHandler)
    }

    private func run(_ descriptor: CommandDescriptor, _ arguments: [String: String], _ done: @escaping (Error?) -> Void) {
        guard let perform = bridge?.perform else { return done(ExtensionHostError.noWindow) }
        Task {
            do {
                try await perform(descriptor, arguments)
                done(nil)
            } catch {
                done(error)
            }
        }
    }
}

/// An extension page that an update closed, with the place it comes back to.
struct ClosedPage: Equatable {
    let location: String
    let place: TabPlace?
}
