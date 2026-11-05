import AppKit
import WebKit

/// Holds the web view and WebKit's docked inspector. WebKit sets both frames, with a bottom inspector at y = 0, so this view
/// stays unflipped, resizes its subviews by their masks and never lays them out itself.
final class InspectorDock: NSView {
    let webView: WKWebView

    init(webView: WKWebView) {
        self.webView = webView
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        autoresizesSubviews = true
        webView.frame = bounds
        webView.autoresizingMask = [.width, .height]
        addSubview(webView)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    /// The inspector's view, once WebKit has docked it here.
    var dockedInspector: NSView? {
        subviews.first { $0 !== webView }
    }
}
