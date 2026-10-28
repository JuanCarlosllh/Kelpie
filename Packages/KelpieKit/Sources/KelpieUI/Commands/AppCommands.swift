import AppKit
import KelpieCore

@MainActor
public enum AppCommands {
    public static func register(in registry: CommandRegistry, windows: MainWindows) {
        registry.register(.newWindow) { _ in windows.open() }
        registry.register(.quit) { _ in
            // Deferred so the control reply for app.quit is written before the quit drain starts.
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}
