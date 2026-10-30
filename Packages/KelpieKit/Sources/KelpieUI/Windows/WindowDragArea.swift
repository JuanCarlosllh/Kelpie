import AppKit
import SwiftUI

enum TitleBarDoubleClick: Equatable {
    case zoom, minimize, ignore

    /// The Desktop & Dock choice in System Settings. No value means zoom.
    init(setting: String?) {
        switch setting {
        case "Minimize": self = .minimize
        case "None": self = .ignore
        default: self = .zoom
        }
    }
}

/// Empty strip space in the title row moves the window, like a title bar.
/// It is a control because AppKit leaves only controls out of the region where the window server moves the window by itself.
final class WindowDragView: NSControl {
    override var mouseDownCanMoveWindow: Bool {
        false
    }

    override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        guard let window, event.locationInWindow.y >= window.contentLayoutRect.maxY else { return super.mouseDown(with: event) }
        guard event.clickCount == 2 else { return window.performDrag(with: event) }
        switch TitleBarDoubleClick(setting: UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick")) {
        case .zoom: window.performZoom(nil)
        case .minimize: window.performMiniaturize(nil)
        case .ignore: break
        }
    }
}

struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context _: Context) -> WindowDragView {
        WindowDragView()
    }

    func updateNSView(_: WindowDragView, context _: Context) {}
}
