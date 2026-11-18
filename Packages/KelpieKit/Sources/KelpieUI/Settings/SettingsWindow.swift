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
        model.confirm = { [weak self] text in await self?.confirm(text) ?? false }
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

    func confirm(_ text: CloseText) async -> Bool {
        guard let window else { return false }
        return await CloseAlert.confirm(text, in: window)
    }

    /// Nil when `number` is another window.
    func capture(window number: Int) async throws(CaptureError) -> Data? {
        guard let window, window.isVisible, window.windowNumber == number else { return nil }
        return try await WindowRender.png(of: window)
    }

    /// A setting row shows its failure from the model, and any other control gets its failure through `failed`.
    @discardableResult
    func run(
        _ descriptor: CommandDescriptor,
        _ arguments: [String: String],
        failed: @escaping @MainActor (any Error) -> Void = { _ in },
    ) -> Task<Void, Never> {
        Task {
            do {
                try await registry.run(descriptor.id, arguments: arguments)
            } catch {
                Log.commands.commandFailed(descriptor, from: "settings", error)
                failed(error)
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
        // The open animation shows the sidebar before its icons redraw for the key window, so they blink.
        window.animationBehavior = .none
        window.setContentSize(NSSize(width: 760, height: 540))
        window.center()
        return window
    }
}
