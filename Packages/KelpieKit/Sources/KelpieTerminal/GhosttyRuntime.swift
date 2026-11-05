// Callback handling adapted from Ghostty (https://github.com/ghostty-org/ghostty), MIT licence. See THIRD_PARTY_NOTICES.md.
import AppKit
import GhosttyKit
import KelpieCore
import Synchronization

enum SurfaceEvent: Sendable {
    case title(String)
    case workingDirectory(String)
    case childExited(UInt32)
    case commandFinished(UInt32)
    case bell
    case mouseShape(ghostty_action_mouse_shape_e)
    case openURL(URL)
}

@MainActor
protocol GhosttyEvents: AnyObject {
    func surface(for id: TerminalID) -> ghostty_surface_t?
    func handle(_ event: SurfaceEvent, from id: TerminalID)
    func requestClose(_ id: TerminalID, processAlive: Bool)
    func confirmPaste(_ id: TerminalID, contents: [ClipboardContent], state: ClipboardState)
    func colorSchemeChanged(_ scheme: ghostty_color_scheme_e)
}

extension TerminalID {
    init?(userdata: UnsafeMutableRawPointer?) {
        guard let userdata else { return nil }
        self.init(rawValue: Int(bitPattern: userdata))
    }

    init?(surface: ghostty_surface_t?) {
        guard let surface else { return nil }
        self.init(userdata: ghostty_surface_userdata(surface))
    }

    var userdata: UnsafeMutableRawPointer? {
        UnsafeMutableRawPointer(bitPattern: rawValue)
    }
}

@MainActor
final class GhosttyRuntime {
    let app: ghostty_app_t
    weak var events: GhosttyEvents?
    private(set) var config: GhosttyConfig
    private let sources: ConfigSources
    private var observers: [NSObjectProtocol] = []
    private var appearance: NSKeyValueObservation?
    private(set) var colorScheme = GHOSTTY_COLOR_SCHEME_LIGHT
    private var freed = false

    var diagnostics: [String] {
        config.diagnostics
    }

    private nonisolated static let shared = Holder()
    private nonisolated static let threadReported = Mutex(false)

    private struct ConfigSources {
        let user: UserConfig
        let settings: URL?
        let kelpie: URL
    }

    private init(app: ghostty_app_t, config: GhosttyConfig, sources: ConfigSources) {
        self.app = app
        self.config = config
        self.sources = sources
    }

    static func start(user: UserConfig, settings: URL? = nil, kelpie: URL?) throws(TerminalError) -> GhosttyRuntime {
        guard let kelpie else {
            Log.terminal.fault("Kelpie's Ghostty config is missing from the app bundle")
            throw .unavailable
        }
        let sources = ConfigSources(user: user, settings: settings, kelpie: kelpie)
        let config = try GhosttyConfig(user: user, settings: settings, kelpie: kelpie)
        var callbacks = runtimeCallbacks()
        guard let app = ghostty_app_new(&callbacks, config.raw) else {
            Log.terminal.fault("ghostty_app_new failed")
            throw .unavailable
        }
        let runtime = GhosttyRuntime(app: app, config: config, sources: sources)
        shared.runtime = runtime
        shared.byApp[UInt(bitPattern: app)] = Weak(runtime: runtime)
        runtime.observeApplication()
        return runtime
    }

    /// Ghostty sends the new config to every surface and keeps its own copy for new ones.
    func reload() throws(TerminalError) {
        guard !freed else { throw .unavailable }
        let next = try GhosttyConfig(user: sources.user, settings: sources.settings, kelpie: sources.kelpie)
        ghostty_app_update_config(app, next.raw)
        config = next
    }

    func inherited() -> [SettingKey: InheritedSetting] {
        guard let user = try? GhosttyConfig(user: sources.user, kelpie: sources.kelpie, reportsDiagnostics: false),
              let defaults = try? GhosttyConfig(user: .none, kelpie: sources.kelpie)
        else { return [:] }
        return TerminalOptions.inherited(user: user, defaults: defaults)
    }

    /// Ghostty answers with a soft `reload_config`, which `reapply` serves with the current config.
    func follow(_ appearance: NSAppearance) {
        let scheme = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? GHOSTTY_COLOR_SCHEME_DARK : GHOSTTY_COLOR_SCHEME_LIGHT
        guard !freed, scheme != colorScheme else { return }
        colorScheme = scheme
        ghostty_app_set_color_scheme(app, scheme)
        events?.colorSchemeChanged(scheme)
    }

    private func reapply(to id: TerminalID?) {
        guard !freed else { return }
        guard let id else { return ghostty_app_update_config(app, config.raw) }
        events?.surface(for: id).map { ghostty_surface_update_config($0, config.raw) }
    }

    /// Ghostty calls these from its own threads, so they must not inherit main-actor isolation.
    private nonisolated static func runtimeCallbacks() -> ghostty_runtime_config_s {
        ghostty_runtime_config_s(
            userdata: nil,
            supports_selection_clipboard: false,
            wakeup_cb: { _ in GhosttyRuntime.wakeup() },
            action_cb: { app, target, action in GhosttyRuntime.action(app: app, target: target, action: action) },
            read_clipboard_cb: { userdata, location, state, mimes, count, _ in
                GhosttyRuntime.readClipboard(userdata, location: location, state: state, mimes: mimes, count: count)
            },
            confirm_read_clipboard_cb: { userdata, confirm, state, request in
                GhosttyRuntime.confirmReadClipboard(userdata, confirm: confirm, state: state, request: request)
            },
            write_clipboard_cb: { _, location, content, count, confirm in
                GhosttyRuntime.writeClipboard(location: location, content: content, count: count, confirm: confirm)
            },
            close_surface_cb: { userdata, processAlive in GhosttyRuntime.closeSurface(userdata, processAlive: processAlive) },
        )
    }

    func tick() {
        guard !freed else { return }
        ghostty_app_tick(app)
    }

    func shutdown() {
        guard !freed else { return }
        freed = true
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        appearance?.invalidate()
        appearance = nil
        if Self.shared.runtime === self { Self.shared.runtime = nil }
        Self.shared.byApp[UInt(bitPattern: app)] = nil
        ghostty_app_free(app)
    }

    private func observeApplication() {
        ghostty_app_set_focus(app, NSApp?.isActive ?? false)
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self.map { ghostty_app_set_focus($0.app, true) } }
            },
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self.map { ghostty_app_set_focus($0.app, false) } }
            },
            center.addObserver(forName: NSTextInputContext.keyboardSelectionDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self.map { ghostty_app_keyboard_changed($0.app) } }
            },
        ]
        appearance = NSApp?.observe(\.effectiveAppearance, options: [.initial, .new]) { [weak self] app, _ in
            MainActor.assumeIsolated { self?.follow(app.effectiveAppearance) }
        }
    }

    private nonisolated static func onMain(app: UInt? = nil, _ body: @escaping @MainActor @Sendable (GhosttyRuntime) -> Void) {
        let run: @MainActor @Sendable () -> Void = {
            let runtime = if let app { shared.byApp[app]?.runtime } else { shared.runtime }
            if let runtime { body(runtime) }
        }
        if Thread.isMainThread {
            MainActor.assumeIsolated(run)
        } else {
            DispatchQueue.main.async { MainActor.assumeIsolated(run) }
        }
    }

    private nonisolated static func wakeup() {
        DispatchQueue.main.async { MainActor.assumeIsolated { shared.byApp.values.forEach { $0.runtime?.tick() } } }
    }

    private nonisolated static func action(app: ghostty_app_t?, target: ghostty_target_s, action: ghostty_action_s) -> Bool {
        if threadReported.withLock({ reported in defer { reported = true }; return !reported }) {
            Log.terminal.info("Ghostty actions arrive on the main thread: \(Thread.isMainThread, privacy: .public)")
        }
        let app = UInt(bitPattern: app)
        if action.tag == GHOSTTY_ACTION_RELOAD_CONFIG, action.action.reload_config.soft {
            let id = target.tag == GHOSTTY_TARGET_SURFACE ? TerminalID(surface: target.target.surface) : nil
            onMain(app: app) { $0.reapply(to: id) }
            return true
        }
        guard target.tag == GHOSTTY_TARGET_SURFACE, let id = TerminalID(surface: target.target.surface),
              let event = surfaceEvent(action) else { return false }
        onMain(app: app) { $0.events?.handle(event, from: id) }
        // Returning false for a child exit lets Ghostty print its own exit message in the terminal.
        if case .childExited = event { return false }
        return true
    }

    nonisolated static func surfaceEvent(_ action: ghostty_action_s) -> SurfaceEvent? {
        switch action.tag {
        case GHOSTTY_ACTION_SET_TITLE:
            action.action.set_title.title.map { .title(String(cString: $0)) }
        case GHOSTTY_ACTION_PWD:
            action.action.pwd.pwd.map { .workingDirectory(String(cString: $0)) }
        case GHOSTTY_ACTION_RING_BELL:
            .bell
        case GHOSTTY_ACTION_COMMAND_FINISHED:
            action.action.command_finished.exit_code >= 0 ? .commandFinished(UInt32(action.action.command_finished.exit_code)) : nil
        case GHOSTTY_ACTION_SHOW_CHILD_EXITED:
            .childExited(action.action.child_exited.exit_code)
        case GHOSTTY_ACTION_MOUSE_SHAPE:
            .mouseShape(action.action.mouse_shape)
        case GHOSTTY_ACTION_OPEN_URL:
            webLink(action.action.open_url).map { .openURL($0) }
        default:
            nil
        }
    }

    /// Only web links become browser tabs; returning no event leaves the rest to Ghostty's own opener. `url` is not NUL-terminated.
    private nonisolated static func webLink(_ link: ghostty_action_open_url_s) -> URL? {
        guard let pointer = link.url, link.len > 0,
              let text = String(bytes: UnsafeRawBufferPointer(start: pointer, count: Int(link.len)), encoding: .utf8),
              let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased()), url.host()?.isEmpty == false else { return nil }
        return url
    }

    private nonisolated static func readClipboard(
        _ userdata: UnsafeMutableRawPointer?,
        location: ghostty_clipboard_e,
        state: UnsafeMutableRawPointer?,
        mimes: UnsafePointer<UnsafePointer<CChar>?>?,
        count: Int,
    ) -> ghostty_clipboard_read_result_e {
        guard Thread.isMainThread, location == GHOSTTY_CLIPBOARD_STANDARD, let id = TerminalID(userdata: userdata) else {
            return GHOSTTY_CLIPBOARD_READ_UNSUPPORTED
        }
        let requested = (0 ..< count).compactMap { index in mimes?[index].map { String(cString: $0) } }
        let state = ClipboardState(raw: state)
        let started = MainActor.assumeIsolated { () -> Bool? in
            guard let surface = shared.runtime?.events?.surface(for: id) else { return nil }
            let contents = Clipboard.read(requested)
            guard !contents.isEmpty else { return false }
            Clipboard.complete(surface, contents: contents, available: Clipboard.available(), state: state)
            return true
        }
        return switch started {
        case nil: GHOSTTY_CLIPBOARD_READ_UNSUPPORTED
        case false: GHOSTTY_CLIPBOARD_READ_UNAVAILABLE
        case true: GHOSTTY_CLIPBOARD_READ_STARTED
        }
    }

    private nonisolated static func confirmReadClipboard(
        _ userdata: UnsafeMutableRawPointer?,
        confirm: UnsafePointer<ghostty_clipboard_confirm_s>?,
        state: UnsafeMutableRawPointer?,
        request: ghostty_clipboard_request_e,
    ) {
        guard let id = TerminalID(userdata: userdata) else { return }
        let contents = confirm.map { ClipboardContent.copy($0.pointee.contents, count: $0.pointee.contents_len) } ?? []
        let state = ClipboardState(raw: state)
        let paste = request == GHOSTTY_CLIPBOARD_REQUEST_PASTE
        onMain { runtime in
            guard let surface = runtime.events?.surface(for: id) else { return }
            if paste {
                runtime.events?.confirmPaste(id, contents: contents, state: state)
            } else {
                ghostty_surface_deny_clipboard_request(surface, state.raw)
            }
        }
    }

    private nonisolated static func writeClipboard(
        location: ghostty_clipboard_e,
        content: UnsafePointer<ghostty_clipboard_content_s>?,
        count: Int,
        confirm: Bool,
    ) {
        guard location == GHOSTTY_CLIPBOARD_STANDARD else { return }
        let contents = ClipboardContent.copy(content, count: count)
        onMain { _ in
            guard !confirm else {
                Log.terminal.notice("dropped a clipboard write that needs confirmation")
                return
            }
            Clipboard.write(contents)
        }
    }

    private nonisolated static func closeSurface(_ userdata: UnsafeMutableRawPointer?, processAlive: Bool) {
        guard let id = TerminalID(userdata: userdata) else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated { shared.runtime?.events?.requestClose(id, processAlive: processAlive) }
        }
    }

    private struct Weak {
        weak var runtime: GhosttyRuntime?
    }

    private final class Holder: @unchecked Sendable {
        /// Tests run several runtimes at once, so each one ticks and an action goes to the runtime of its app.
        var byApp: [UInt: Weak] = [:]
        /// Written and read only on the main actor.
        weak var runtime: GhosttyRuntime?
    }
}
