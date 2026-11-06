import AppKit
import KelpieCore
import UniformTypeIdentifiers
import WebKit

extension MainWindow {
    /// Extensions see every browser tab in the order it opened, and as active the one last focused in the selected space.
    func syncExtensions() {
        guard let bridge = try? extensionHost().bridge else { return }
        if bridge.perform == nil { connect(bridge) }
        let browsers = tabs.all(BrowserContent.self).compactMap { content in content.tab.map { ($0, content) } }.sorted { $0.0 < $1.0 }
        let shown = Set(workspace.layout(of: workspace.selected).terminals)
        let selected = workspace.layout(of: workspace.selected).panes.map(\.selected)
        let candidates = [workspace.focusedTerminal, bridge.snapshot.active] + selected.map(Optional.some)
        let active = candidates.compactMap(\.self).first { id in shown.contains(id) && browsers.contains { $0.0 == id } }
        bridge.sync(.init(
            tabs: browsers.map(\.0),
            active: active,
            pages: Dictionary(uniqueKeysWithValues: browsers.map { id, content in
                (id, ExtensionTabEvents.Page(title: content.title, url: content.location, isLoading: content.isLoading))
            }),
        ))
    }

    func extensionHost() throws -> ExtensionHost {
        guard let host = (documentKinds.first { $0.kind == .browser } as? BrowserKind)?.host else { throw ExtensionHostError.notLoaded }
        return host
    }

    /// The panel and the sheet stand in for the user's `grant=all`, which the command still needs.
    public func chooseExtension() {
        show()
        Task {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.allowedContentTypes = [.zip, .init(filenameExtension: "crx")].compactMap(\.self)
            panel.prompt = "Review"
            guard await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return }
            do {
                let review = try await ExtensionReview(WKWebExtension(resourceBaseURL: url))
                guard await ExtensionSheet.confirm(review, in: window) else { return }
                run(.installExtension, ["path": url.path, "grant": "all"])
            } catch {
                present(error, from: .installExtension)
            }
        }
    }

    /// Add to Kelpie downloads the package to show what it asks for, and the command downloads and checks it again to install it,
    /// refusing a version the sheet did not show.
    func chooseStoreExtension(_ id: String) {
        Task {
            let staging = FileManager.default.temporaryDirectory.appending(path: "kelpie-review-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: staging) }
            do {
                let host = try extensionHost()
                let review = try await ExtensionReview(WKWebExtension(resourceBaseURL: host.downloads.fetch(id, into: staging)))
                guard await ExtensionSheet.confirm(review, in: window) else { return }
                var arguments = ["store": id, "grant": "all"]
                if !review.version.isEmpty { arguments["version"] = review.version }
                run(.installExtension, arguments)
            } catch {
                present(error, from: .installExtension)
            }
        }
    }

    /// The button acts for its tab, so the tab comes to front first, as a click on it would.
    func runExtensionAction(_ request: ExtensionActionRequest) throws {
        let content = try browser(request.tab)
        guard let tab = content.tab else { throw CommandError.invalidArguments("the tab is not ready") }
        try select(terminal: tab)
        try extensionHost().performAction(request.id, in: tab)
    }

    /// Every tab action an extension asks for runs as the command its menu item would run.
    private func connect(_ bridge: ExtensionBridge) {
        bridge.perform = { [weak self] descriptor, arguments in
            guard let self else { throw ExtensionHostError.noWindow }
            try await registry.run(descriptor.id, arguments: arguments)
        }
        bridge.content = { [weak self] id in self?.tabs.content(of: id) as? BrowserContent }
        bridge.pane = { [weak self] id in
            guard let self, let space = workspace.space(of: id) else { return nil }
            return workspace.layout(of: space).pane(of: id)?.id
        }
    }
}
