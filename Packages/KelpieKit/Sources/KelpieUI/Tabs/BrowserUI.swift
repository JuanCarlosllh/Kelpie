import AppKit
import WebKit

/// Popups become tabs, dialogs show as sheets only while their tab is on screen, and the camera and microphone stay off.
@MainActor
final class BrowserUI: NSObject, WKUIDelegate {
    weak var content: BrowserContent?
    private var sheets: [NSWindow] = []

    func webView(
        _: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures _: WKWindowFeatures,
    ) -> WKWebView? {
        // A web address from an extension page opens as a web tab, as its links do, since the popup would hold the extension's view.
        if let url = action.request.url, content?.isExtensionPage == true, ["http", "https"].contains(url.scheme?.lowercased()) {
            content?.onOpen?(url)
            return nil
        }
        return content?.onPopup?(configuration)
    }

    func webViewDidClose(_: WKWebView) {
        content?.onClose?()
    }

    func webView(_: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        _ = await present(message, from: frame, buttons: ["OK"])
    }

    func webView(_: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await present(message, from: frame, buttons: ["OK", "Cancel"]) == .alertFirstButtonReturn
    }

    func webView(
        _: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo,
    ) async -> String? {
        let field = NSTextField(string: defaultText ?? "")
        field.frame = NSRect(x: 0, y: 0, width: 260, height: 22)
        return await present(prompt, from: frame, buttons: ["OK", "Cancel"], accessory: field) == .alertFirstButtonReturn ? field.stringValue : nil
    }

    func webView(
        _: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame _: WKFrameInfo,
    ) async -> [URL]? {
        guard let window = shownWindow else { return nil }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        let response = await track(panel) { await panel.beginSheetModal(for: window) }
        return response == .OK ? panel.urls : nil
    }

    func webView(
        _: WKWebView, decideMediaCapturePermissionsFor _: WKSecurityOrigin, initiatedBy _: WKFrameInfo, type _: WKMediaCaptureType,
    ) async -> WKPermissionDecision {
        .deny
    }

    /// WebKit waits for every dialog, so a tab that ends with one open answers it as cancelled.
    func endSheets() {
        for sheet in sheets {
            sheet.sheetParent?.endSheet(sheet, returnCode: .cancel)
        }
    }

    private var shownWindow: NSWindow? {
        guard let page = content?.page, !page.isHiddenOrHasHiddenAncestor else { return nil }
        return page.window
    }

    private func present(
        _ message: String, from frame: WKFrameInfo, buttons: [String], accessory: NSView? = nil,
    ) async -> NSApplication.ModalResponse {
        guard let window = shownWindow else { return .cancel }
        let alert = NSAlert()
        alert.messageText = frame.securityOrigin.host.isEmpty ? "This page says" : "\(frame.securityOrigin.host) says"
        alert.informativeText = message
        buttons.forEach { alert.addButton(withTitle: $0) }
        alert.accessoryView = accessory
        return await track(alert.window) { await alert.beginSheetModal(for: window) }
    }

    private func track(_ sheet: NSWindow, _ show: () async -> NSApplication.ModalResponse) async -> NSApplication.ModalResponse {
        sheets.append(sheet)
        defer { sheets.removeAll { $0 === sheet } }
        return await show()
    }
}
