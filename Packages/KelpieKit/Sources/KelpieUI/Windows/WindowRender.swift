import AppKit
import KelpieCore

enum WindowRender {
    @MainActor
    static func png(of view: NSView) throws(CaptureError) -> Data {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw .renderFailed }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { throw .renderFailed }
        return png
    }
}
