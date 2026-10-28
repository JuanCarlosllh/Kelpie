import AppKit
import KelpieCore
import SwiftUI

@MainActor
public final class MainWindows: NSObject, NSWindowDelegate, AppStateReporting, WindowCapturing {
    private let version: String
    private var windows: [NSWindow] = []

    public init(version: String) {
        self.version = version
    }

    public func open() {
        let host = NSHostingController(rootView: MainView())
        host.sceneBridgingOptions = [.toolbars]
        let window = NSWindow(contentViewController: host)
        window.title = "Kelpie"
        window.setContentSize(NSSize(width: 1100, height: 720))
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.delegate = self
        if let previous = windows.last {
            window.setFrameTopLeftPoint(window.cascadeTopLeft(from: NSPoint(x: previous.frame.minX, y: previous.frame.maxY)))
        } else {
            window.center()
        }
        windows.append(window)
        window.makeKeyAndOrderFront(nil)
    }

    public func windowWillClose(_ notification: Notification) {
        windows.removeAll { $0 === notification.object as? NSWindow }
    }

    public func snapshot() -> AppSnapshot {
        let visible = windows.filter(\.isVisible).map {
            WindowSnapshot(number: $0.windowNumber, title: $0.title, isKey: $0.isKeyWindow, frame: $0.frame)
        }
        return AppSnapshot(version: version, windows: visible)
    }

    public func capture(window number: Int?) throws(CaptureError) -> Data {
        let visible = NSApp.orderedWindows.filter { candidate in windows.contains { $0 === candidate } && candidate.isVisible }
        let target = number.map { number in visible.first { $0.windowNumber == number } } ?? visible.first
        guard let frameView = target?.contentView?.superview else { throw .noWindow }
        return try WindowRender.png(of: frameView)
    }
}

extension MainWindows: TerminalHosting {
    public func open(_: TerminalLaunch) async throws(TerminalError) -> TerminalID {
        throw .unavailable
    }

    public func close(_ id: TerminalID?) throws(TerminalError) {
        throw id.map(TerminalError.unknown) ?? .noTerminal
    }

    public func text(of id: TerminalID?) throws(TerminalError) -> String {
        throw id.map(TerminalError.unknown) ?? .noTerminal
    }
}
