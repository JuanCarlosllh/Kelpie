import Foundation
import KelpieCore

/// The socket sees both windows through this one reporter. The settings window stays out of `windows`.
@MainActor
public final class AppWindows: AppStateReporting, WindowCapturing {
    private let main: MainWindow
    private let settings: SettingsWindow

    public init(main: MainWindow, settings: SettingsWindow) {
        self.main = main
        self.settings = settings
    }

    public func snapshot() -> AppSnapshot {
        var snapshot = main.snapshot()
        snapshot.settings = settings.snapshot()
        return snapshot
    }

    public func capture(window number: Int?) async throws(CaptureError) -> Data {
        if let number, let png = try await settings.capture(window: number) {
            return png
        }
        if let number, let png = try await main.model.pullRequestCard.capture(window: number) {
            return png
        }
        return try await main.capture(window: number)
    }
}
