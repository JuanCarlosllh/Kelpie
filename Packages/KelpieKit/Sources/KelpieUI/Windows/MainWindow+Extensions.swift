import AppKit
import KelpieCore

extension MainWindow {
    /// Extensions see every browser tab in the order it opened, and as active the one last focused in the selected space.
    func syncExtensions() {
        guard let bridge = (documentKinds.first { $0.kind == .browser } as? BrowserKind)?.host?.bridge else { return }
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
