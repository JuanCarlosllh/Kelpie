import Foundation
import GhosttyKit
import KelpieCore

@MainActor
final class GhosttyRuntime {
    let app: ghostty_app_t
    private let config: GhosttyConfig

    var diagnostics: [String] {
        config.diagnostics
    }

    private init(app: ghostty_app_t, config: GhosttyConfig) {
        self.app = app
        self.config = config
    }

    static func start(user: UserConfig, kelpie: URL?) throws(TerminalError) -> GhosttyRuntime {
        guard let kelpie else {
            Log.terminal.fault("Kelpie's Ghostty config is missing from the app bundle")
            throw .unavailable
        }
        let config = try GhosttyConfig(user: user, kelpie: kelpie)
        let holder = Holder()
        var callbacks = ghostty_runtime_config_s(
            userdata: Unmanaged.passUnretained(holder).toOpaque(),
            supports_selection_clipboard: false,
            wakeup_cb: { userdata in GhosttyRuntime.wakeup(userdata) },
            action_cb: { _, _, _ in false },
            read_clipboard_cb: { _, _, _, _, _, _ in GHOSTTY_CLIPBOARD_READ_UNSUPPORTED },
            confirm_read_clipboard_cb: { _, _, _, _ in },
            write_clipboard_cb: { _, _, _, _, _ in },
            close_surface_cb: { _, _ in },
        )
        guard let app = ghostty_app_new(&callbacks, config.raw) else {
            Log.terminal.fault("ghostty_app_new failed")
            throw .unavailable
        }
        let runtime = GhosttyRuntime(app: app, config: config)
        holder.runtime = runtime
        retained.append(holder)
        return runtime
    }

    func tick() {
        ghostty_app_tick(app)
    }

    private nonisolated static func wakeup(_ userdata: UnsafeMutableRawPointer?) {
        guard let userdata else { return }
        let holder = Unmanaged<Holder>.fromOpaque(userdata).takeUnretainedValue()
        DispatchQueue.main.async {
            MainActor.assumeIsolated { holder.runtime?.tick() }
        }
    }

    private static var retained: [Holder] = []

    private final class Holder: @unchecked Sendable {
        /// Written once on the main actor before Ghostty can call back, and read only on the main actor.
        weak var runtime: GhosttyRuntime?
    }
}
