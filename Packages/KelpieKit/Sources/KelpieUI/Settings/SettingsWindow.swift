import AppKit
import KelpieCore
import SwiftUI

@MainActor
public final class SettingsWindow {
    public let model: SettingsModel
    private let registry: CommandRegistry
    private var window: NSWindow?

    public init(model: SettingsModel, registry: CommandRegistry) {
        self.model = model
        self.registry = registry
        model.window = self
    }

    public func show() {
        let window = window ?? makeWindow()
        self.window = window
        window.makeKeyAndOrderFront(nil)
    }

    public func snapshot() -> SettingsSnapshot {
        SettingsSnapshot(
            window: window.flatMap { $0.isVisible ? $0.windowNumber : nil },
            section: model.section,
            query: model.query,
            values: model.values.stored,
            jira: model.jiraSnapshot,
            themes: model.themesSnapshot,
        )
    }

    /// Nil when `number` is another window.
    func capture(window number: Int) async throws(CaptureError) -> Data? {
        guard let window, window.isVisible, window.windowNumber == number else { return nil }
        return try await WindowRender.png(of: window)
    }

    /// The row shows a failure from the model, so the window only logs it.
    @discardableResult
    func run(_ descriptor: CommandDescriptor, _ arguments: [String: String]) -> Task<Void, Never> {
        Task {
            do {
                try await registry.run(descriptor.id, arguments: arguments)
            } catch {
                Log.commands.error("\(descriptor.id.rawValue, privacy: .public) failed from settings: \(String(describing: error), privacy: .public)")
            }
        }
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
        window.styleMask.insert(.fullSizeContentView)
        window.toolbarStyle = .unified
        window.title = "Settings"
        window.tabbingMode = .disallowed
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 760, height: 540))
        window.center()
        return window
    }
}
