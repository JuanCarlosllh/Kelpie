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

    func refreshHeader() {
        if addressField.currentEditor() == nil { addressField.stringValue = shownAddress }
        page.show(BrowserHeader(
            state: BrowserHeader.State(
                canGoBack: webView.canGoBack, canGoForward: webView.canGoForward, isLoading: webView.isLoading,
                inspector: inspector, problem: problem,
            ),
            field: addressField,
        ) { [weak self] descriptor in self?.headerAction(descriptor) })
    }

    /// The reload button turns into Stop while a page loads, so it reads the state at the click, not at the last redraw.
    func headerAction(_ descriptor: CommandDescriptor) {
        if descriptor == .reloadBrowser || descriptor == .stopBrowser {
            reloadOrStop(isLoading: webView.isLoading)
        } else {
            runOnTab(descriptor)
        }
    }
}
