import AppKit
import KelpieCore
import WebKit

extension MainWindow {
    /// A new tab never reuses one with the same URL, because pages move. Beside a terminal the keys stay in that terminal.
    func openBrowser(_ request: BrowserOpenRequest) throws {
        let space = try browserSpace(for: request)
        guard !workspace.isDeleting(space) else { throw TerminalError.worktreeDeleting }
        let content = try browserKind().content(at: request.url?.absoluteString ?? BrowserAddress.blank) { [weak self] in self?.scheduleSync(.tab) }
        let id = try place(content, in: space, pane: request.pane, beside: request.beside)
        guard request.beside == nil else {
            try workspace.reveal(id)
            return sync()
        }
        try select(terminal: id)
        if request.url == nil { content.focusURL() }
    }

    func openInBrowser(_ request: FilesOpenInBrowserRequest) throws {
        let space = workspace.selected
        guard !workspace.isDeleting(space) else { throw TerminalError.worktreeDeleting }
        let content = try browserKind().content(at: request.page.url.absoluteString, folder: request.page.folder) { [weak self] in self?.scheduleSync(.tab) }
        try select(terminal: place(content, in: space, pane: nil))
    }

    /// A saved file page comes back with read access to the folder of the space that holds it, or not at all.
    func openSaved(_ document: SavedDocument, as kind: any DocumentKind) throws -> any TabContent {
        guard let browser = kind as? BrowserKind else { return try kind.open(document.location) { [weak self] in self?.scheduleSync(.tab) } }
        let folder = workspace.space(of: document.id).flatMap { $0 == .scratchpad ? nil : workspace.startFolder(of: $0, home: home) }
        return try browser.content(at: document.location, folder: folder) { [weak self] in self?.scheduleSync(.tab) }
    }

    /// An options page opens as a tab of the selected space, or of `pane`, in a view built from its extension's context.
    func openExtensionOptions(_ request: ExtensionOptionsRequest) throws {
        let kind = try browserKind()
        guard let host = kind.host else { throw ExtensionHostError.notLoaded }
        let page = try host.optionsPage(of: request.id)
        let space = try request.pane.map { pane in
            guard let space = workspace.space(of: pane) else { throw CommandError.invalidArguments("no pane \(pane.rawValue)") }
            return space
        } ?? workspace.selected
        guard !workspace.isDeleting(space) else { throw TerminalError.worktreeDeleting }
        let content = try kind.content(at: page.absoluteString) { [weak self] in self?.scheduleSync(.tab) }
        try select(terminal: place(content, in: space, pane: request.pane))
    }

    /// An extension page that an update closed comes back where it was, and the user keeps the space, the tab and the keys.
    func restoreBrowser(_ page: ClosedPage) throws {
        let content = try browserKind().content(at: page.location) { [weak self] in self?.scheduleSync(.tab) }
        let id = workspace.newDocument(.browser, at: content.location)
        workspace.restore(id, at: page.place)
        add(content, as: id)
        sync()
    }

    func browser(_ id: TabID?) throws -> BrowserContent {
        let id = try resolve(id)
        guard let content = tabs.content(of: id) as? BrowserContent else { throw CommandError.invalidArguments("tab \(id.rawValue) is not a browser tab") }
        return content
    }

    /// ⌘R, ⌘L and ⌥⌘I belong to the focused browser tab, and do nothing in any other tab, as Save does.
    public func browserFromMenu(_ descriptor: CommandDescriptor) {
        guard workspace.focusedTerminal.flatMap(tabs.content(of:)) is BrowserContent else { return }
        run(descriptor)
    }

    func wire(_ content: BrowserContent, as id: TabID) {
        content.onLocation = { [weak self] location in self?.workspace.retarget(id, to: location) }
        content.onPopup = { [weak self] configuration in self?.adoptPopup(configuration, openedBy: id) }
        content.onClose = { [weak self] in try? self?.close(id, force: true) }
        content.onInstall = { [weak self] store in
            if let store { self?.chooseStoreExtension(store) } else { self?.chooseExtension() }
        }
        content.onOpen = { [weak self] url in
            guard let self else { return }
            let pane = workspace.space(of: id).flatMap { workspace.layout(of: $0).pane(of: id)?.id }
            var arguments = ["url": url.absoluteString]
            arguments["pane"] = pane.map { String($0.rawValue) }
            run(.openBrowser, arguments)
        }
    }

    private func browserKind() throws -> BrowserKind {
        guard let kind = documentKinds.first(where: { $0.kind == .browser }) as? BrowserKind else {
            throw CommandError.invalidArguments("this build cannot open browser tabs")
        }
        return kind
    }

    private func browserSpace(for request: BrowserOpenRequest) throws -> Space {
        if let pane = request.pane {
            guard let space = workspace.space(of: pane) else { throw CommandError.invalidArguments("no pane \(pane.rawValue)") }
            return space
        }
        if let beside = request.beside {
            guard let space = workspace.space(of: beside) else { throw TerminalError.unknown(beside) }
            return space
        }
        return workspace.selected
    }

    /// A new tab goes beside a terminal, into a pane or into the space, and leaves nothing half made when that fails.
    private func place(_ content: BrowserContent, in space: Space, pane: PaneID?, beside: TabID? = nil) throws -> TabID {
        let id = workspace.newDocument(.browser, at: content.location)
        do {
            if let beside {
                try workspace.openBrowser(id, beside: beside)
            } else if let pane {
                try workspace.open(id, in: pane)
            } else {
                workspace.attach(id, to: space)
            }
        } catch {
            workspace.detach(id)
            throw error
        }
        add(content, as: id)
        return id
    }

    private func add(_ content: BrowserContent, as id: TabID) {
        hideControlPanel()
        stack.add(content.view)
        tabs.add(content, as: id)
        content.attach(as: id) { [weak self] descriptor, arguments in self?.run(descriptor, arguments) }
        wire(content, as: id)
    }

    /// WebKit loads the popup's page into the view returned here, and needs it built from its own configuration.
    private func adoptPopup(_ configuration: WKWebViewConfiguration, openedBy opener: TabID) -> WKWebView? {
        guard let space = workspace.space(of: opener), !workspace.isDeleting(space), let pane = workspace.layout(of: space).pane(of: opener)?.id,
              let kind = try? browserKind(), let from = tabs.content(of: opener) as? BrowserContent else { return nil }
        let content = kind.popup(configuration, openedBy: from) { [weak self] in self?.scheduleSync(.tab) }
        let id = workspace.newDocument(.browser, at: BrowserAddress.blank)
        do {
            try workspace.open(id, in: pane)
        } catch {
            workspace.detach(id)
            return nil
        }
        add(content, as: id)
        try? select(terminal: id)
        return content.webView
    }
}
