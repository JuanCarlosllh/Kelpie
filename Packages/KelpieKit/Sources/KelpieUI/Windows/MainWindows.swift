import AppKit
import KelpieCore
import KelpieTerminal
import SwiftUI

@MainActor
public final class MainWindows: NSObject, NSWindowDelegate, AppStateReporting, WindowCapturing {
    private static let defaultTitle = "Kelpie"

    private let version: String
    private let terminals: GhosttyTerminals
    private var windows: [NSWindow] = []
    private var contents: [ObjectIdentifier: WindowContent] = [:]

    public init(version: String, terminals: GhosttyTerminals) {
        self.version = version
        self.terminals = terminals
        super.init()
        terminals.onChange = { [weak self] id in self?.terminalChanged(id) }
        terminals.onCloseRequest = { [weak self] id in try? self?.close(id) }
    }

    @discardableResult
    public func open() -> NSWindow {
        let content = WindowContent()
        let host = NSHostingController(rootView: MainView(content: content))
        host.sceneBridgingOptions = [.toolbars]
        let window = NSWindow(contentViewController: host)
        window.title = Self.defaultTitle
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
        contents[ObjectIdentifier(window)] = content
        window.makeKeyAndOrderFront(nil)
        return window
    }

    public func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if let id = content(of: window)?.terminal { try? terminals.close(id) }
        windows.removeAll { $0 === window }
        contents[ObjectIdentifier(window)] = nil
    }

    public func close(window number: Int?) throws(CommandError) {
        let visible = orderedVisibleWindows()
        guard let window = number.map({ number in visible.first { $0.windowNumber == number } }) ?? visible.first else {
            throw .invalidArguments(number.map { "no window \($0)" } ?? "no window to close")
        }
        window.performClose(nil)
    }

    public func shutdownTerminals() {
        for content in contents.values {
            content.terminal = nil
            content.view = nil
        }
        terminals.shutdown()
    }

    public func snapshot() -> AppSnapshot {
        let visible = windows.filter(\.isVisible).map {
            WindowSnapshot(number: $0.windowNumber, title: $0.title, isKey: $0.isKeyWindow, frame: $0.frame)
        }
        let focused = frontmostTerminal()
        let terminalSnapshots = windows.compactMap { window -> TerminalSnapshot? in
            guard let id = content(of: window)?.terminal, let status = terminals.status(of: id) else { return nil }
            return TerminalSnapshot(
                id: id,
                window: window.windowNumber,
                title: status.title,
                workingDirectory: status.workingDirectory,
                exitCode: status.exitCode,
                isFocused: id == focused,
            )
        }
        return AppSnapshot(version: version, windows: visible, terminals: terminalSnapshots)
    }

    public func capture(window number: Int?) throws(CaptureError) -> Data {
        let visible = orderedVisibleWindows()
        let target = number.map { number in visible.first { $0.windowNumber == number } } ?? visible.first
        guard let frameView = target?.contentView?.superview else { throw .noWindow }
        return try WindowRender.png(of: frameView)
    }

    private func orderedVisibleWindows() -> [NSWindow] {
        NSApp.orderedWindows.filter { candidate in windows.contains { $0 === candidate } && candidate.isVisible }
    }

    private func content(of window: NSWindow) -> WindowContent? {
        contents[ObjectIdentifier(window)]
    }

    private func window(holding id: TerminalID) -> NSWindow? {
        windows.first { content(of: $0)?.terminal == id }
    }

    private func frontmostTerminal() -> TerminalID? {
        orderedVisibleWindows().lazy.compactMap { self.content(of: $0)?.terminal }.first
    }

    private func resolve(_ id: TerminalID?) throws(TerminalError) -> TerminalID {
        guard let id else {
            guard let frontmost = frontmostTerminal() else { throw .noTerminal }
            return frontmost
        }
        guard terminals.status(of: id) != nil else { throw .unknown(id) }
        return id
    }

    private func terminalChanged(_ id: TerminalID) {
        guard let window = window(holding: id), let status = terminals.status(of: id) else { return }
        window.title = status.title
    }
}

extension MainWindows: TerminalHosting {
    public func open(_ launch: TerminalLaunch) async throws(TerminalError) -> TerminalID {
        let terminal = try await terminals.open(launch)
        let window = orderedVisibleWindows().first.flatMap { content(of: $0)?.terminal == nil ? $0 : nil } ?? open()
        if let content = content(of: window) {
            content.terminal = terminal.id
            content.view = terminal.view
        }
        window.title = terminals.status(of: terminal.id)?.title ?? Self.defaultTitle
        return terminal.id
    }

    public func close(_ id: TerminalID?) throws(TerminalError) {
        let target = try resolve(id)
        let window = window(holding: target)
        try terminals.close(target)
        guard let window, let content = content(of: window) else { return }
        content.terminal = nil
        content.view = nil
        window.title = Self.defaultTitle
    }

    public func text(of id: TerminalID?) throws(TerminalError) -> String {
        try terminals.text(of: resolve(id))
    }
}
