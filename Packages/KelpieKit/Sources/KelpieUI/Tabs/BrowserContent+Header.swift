import AppKit
import KelpieCore

extension BrowserContent {
    static func makeAddressField() -> NSTextField {
        let field = NSTextField()
        field.placeholderString = "Address"
        field.bezelStyle = .roundedBezel
        field.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        field.lineBreakMode = .byTruncatingTail
        field.cell?.isScrollable = true
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return field
    }

    var shownAddress: String {
        location == BrowserAddress.blank ? "" : location
    }

    func focusURL() {
        if addressField.currentEditor() == nil { addressField.stringValue = shownAddress }
        page.layoutSubtreeIfNeeded()
        page.window?.makeFirstResponder(addressField)
        addressField.currentEditor()?.selectAll(nil)
    }

    func submitAddress() {
        let text = addressField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        runOnTab(.loadBrowser, ["url": text])
    }

    func cancelAddress() {
        addressField.stringValue = shownAddress
        page.window?.makeFirstResponder(webView)
    }

    func reloadOrStop(isLoading: Bool) {
        runOnTab(isLoading ? .stopBrowser : .reloadBrowser)
    }

    func runOnTab(_ descriptor: CommandDescriptor, _ arguments: [String: String] = [:]) {
        guard let tab else { return }
        run?(descriptor, arguments.merging(["terminal": String(tab.rawValue)]) { $1 })
    }

    /// Add to Kelpie follows the page, so a store that moves between pages with `pushState` shows it for the page on screen.
    /// It stays hidden for an installed extension that is off, because an install would replace its grants.
    var headerState: BrowserHeader.State {
        let store = URL(string: location).flatMap(ChromeWebStore.extensionID(from:))
        return BrowserHeader.State(
            canGoBack: webView.canGoBack, canGoForward: webView.canGoForward, isLoading: webView.isLoading,
            inspector: inspector, problem: problem, extensions: isExtensionPage ? [] : extensionButtons(),
            storeID: store.flatMap { isInstalledExtension($0) ? nil : $0 }, folds: page.folds,
        )
    }

    func refreshHeader() {
        if addressField.currentEditor() == nil { addressField.stringValue = shownAddress }
        shownHeader = headerState
        page.show(BrowserHeader(state: shownHeader, field: addressField) { [weak self] descriptor, arguments in
            self?.headerAction(descriptor, arguments)
        })
    }

    /// The reload button turns into Stop while a page loads, so it reads the state at the click, not at the last redraw.
    func headerAction(_ descriptor: CommandDescriptor, _ arguments: [String: String] = [:]) {
        switch descriptor {
        case .reloadBrowser, .stopBrowser: reloadOrStop(isLoading: webView.isLoading)
        case .installExtension: onInstall?(arguments["store"])
        case .clearBrowserData: confirm(.websiteData) { $0.runOnTab(.clearBrowserData) }
        case .removeExtension:
            let name = headerState.extensions.first { $0.id == arguments["extension"] }?.label ?? "extension"
            confirm(.extensionRemoval(name)) { $0.run?(descriptor, arguments) }
        case .openExtensionOptions, .enableExtension: run?(descriptor, arguments)
        default: runOnTab(descriptor, arguments)
        }
    }

    private func confirm(_ text: CloseText, then action: @escaping @MainActor (BrowserContent) -> Void) {
        guard let window = page.window else { return }
        Task { [weak self] in
            guard await CloseAlert.confirm(text, in: window), let self else { return }
            action(self)
        }
    }
}
