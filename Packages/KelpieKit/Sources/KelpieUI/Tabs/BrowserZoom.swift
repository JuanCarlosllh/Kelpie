import AppKit
import WebKit

enum BrowserZoom {
    static let levels = [0.5, 0.67, 0.75, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2, 2.5, 3]

    /// A zoom between two steps, such as one set by a pinch, moves to the next step in that direction.
    static func step(_ direction: Int, from zoom: Double) -> Double {
        if direction > 0 { return levels.first { $0 > zoom + 0.001 } ?? levels.last ?? zoom }
        return levels.last { $0 < zoom - 0.001 } ?? levels.first ?? zoom
    }
}

extension BrowserContent {
    /// Zero returns to Actual Size.
    func zoom(by direction: Int) {
        webView.pageZoom = direction == 0 ? 1 : BrowserZoom.step(direction, from: webView.pageZoom)
    }

    /// WebKit lays the page out at the size of the print view, which starts empty.
    func printPage() {
        guard let window = webView.window else { return }
        let operation = webView.printOperation(with: .shared)
        operation.view?.frame = webView.bounds
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }
}
