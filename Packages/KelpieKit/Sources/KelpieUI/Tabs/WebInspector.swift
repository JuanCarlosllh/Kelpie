import AppKit
import WebKit

/// The only use of private WebKit API: `WKWebView._inspector` and `_WKInspector`. Each selector is checked before it is sent,
/// so a macOS that drops one makes the inspector unavailable instead of crashing.
@MainActor
struct WebInspector {
    static let inspectorSelectors = ["show", "attach", "close", "isVisible"]
    static let developerExtras = "developerExtrasEnabled"

    let webView: WKWebView

    static func enableDeveloperExtras(in preferences: WKPreferences) {
        guard preferences.responds(to: NSSelectorFromString("_setDeveloperExtrasEnabled:")) else { return }
        preferences.setValue(true, forKey: developerExtras)
    }

    var isAvailable: Bool {
        inspector.map { inspector in Self.inspectorSelectors.allSatisfy { inspector.responds(to: NSSelectorFromString($0)) } } ?? false
    }

    var isVisible: Bool {
        guard let inspector, inspector.responds(to: NSSelectorFromString("isVisible")) else { return false }
        return (inspector.value(forKey: "visible") as? Bool) ?? false
    }

    func show() {
        send("show")
    }

    func attach() {
        send("attach")
    }

    func close() {
        send("close")
    }

    private var inspector: NSObject? {
        let selector = NSSelectorFromString("_inspector")
        guard webView.responds(to: selector) else { return nil }
        return webView.perform(selector)?.takeUnretainedValue() as? NSObject
    }

    private func send(_ name: String) {
        let selector = NSSelectorFromString(name)
        guard let inspector, inspector.responds(to: selector) else { return }
        inspector.perform(selector)
    }
}
