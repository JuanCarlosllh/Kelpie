import AppKit
import GhosttyKit
import KelpieCore

@MainActor
public final class GhosttyTerminals {
    public struct Status: Equatable, Sendable {
        public var title: String
        public var workingDirectory: String
        public var exitCode: UInt32?
    }

    public var onChange: ((TerminalID) -> Void)?
    public var onCloseRequest: ((TerminalID) -> Void)?
    public var onFocus: ((TerminalID) -> Void)?
    public var onActivity: ((TerminalID) -> Void)?
    public var onOpenURL: ((TerminalID, URL) -> Void)?

    let runtime: GhosttyRuntime?
    private let settings: URL?
    /// Imported themes, whose terminal colours become Ghostty theme files beside the settings file.
    private let themes: (any ThemeLoading)?
    private let login: Task<[String: String]?, Never>
    private let adjust: @Sendable ([String: String]) -> [String: String]
    private var views: [TerminalID: SurfaceView] = [:]
    private var statuses: [TerminalID: Status] = [:]
    private var commandExits: [TerminalID: UInt32] = [:]
    private var blankWatches: [TerminalID: Task<Void, Never>] = [:]
    private var inheritedSettings: [SettingKey: InheritedSetting] = [:]
    private var terminating = false

    /// `settings` is the generated Ghostty file. It is written from `values` before the first terminal exists.
    /// `adjust` sees the whole environment of a new terminal, so an integration can extend a variable the user set.
    public convenience init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        settings: URL? = nil,
        values: SettingValues = SettingValues(),
        themes: (any ThemeLoading)? = nil,
        adjust: @escaping @Sendable ([String: String]) -> [String: String] = { $0 },
    ) {
        self.init(user: UserConfig(environment: environment), settings: settings, values: values, themes: themes, adjust: adjust)
    }

    init(
        user: UserConfig,
        settings: URL?,
        values: SettingValues,
        themes: (any ThemeLoading)? = nil,
        adjust: @escaping @Sendable ([String: String]) -> [String: String] = { $0 },
    ) {
        self.adjust = adjust
        self.themes = themes
        if let settings { try? Self.write(values, themes: themes, to: settings) }
        runtime = try? GhosttyRuntime.start(user: user, settings: settings, kelpie: GhosttyConfig.bundled)
        self.settings = settings
        let shell = LoginEnvironment.userShell
        login = Task.detached { await LoginEnvironment.resolve(shell: shell) }
        runtime?.events = self
        inheritedSettings = runtime?.inherited() ?? [:]
    }

    /// The login environment a terminal gets, so tools such as git find what the user's shell finds.
    public func shellEnvironment() async -> [String: String] {
        await LoginEnvironment.childEnvironment(login: login.value, launch: [:])
    }

    /// The frame is set before the surface starts, so a program that comes back in a hidden pane sees its real size.
    public func open(
        _ launch: TerminalLaunch,
        id: TerminalID,
        title: String = "Terminal",
        frame: CGRect? = nil,
        admit: () throws(TerminalError) -> Void = {},
    ) async throws(TerminalError) -> NSView {
        guard !terminating else { throw .terminating }
        guard let runtime else { throw .unavailable }
        let environment = await adjust(LoginEnvironment.childEnvironment(login: login.value, launch: launch.environment, orchestrator: launch.orchestrator))
        guard !terminating else { throw .terminating }
        try admit()
        guard views[id] == nil else { throw .launchFailed }
        let view = SurfaceView(id: id)
        if let frame { view.frame = frame }
        view.onFocus = { [weak self] in self?.onFocus?(id) }
        guard let surface = Self.makeSurface(runtime.app, view: view, launch: launch, environment: environment) else {
            Log.terminal.error("Ghostty could not create terminal \(id.rawValue, privacy: .public)")
            throw .launchFailed
        }
        ghostty_surface_set_color_scheme(surface, runtime.colorScheme)
        view.attach(surface)
        views[id] = view
        statuses[id] = Status(title: title, workingDirectory: launch.workingDirectory, exitCode: nil)
        watchFirstText(of: id)
        return view
    }

    /// Terminals that have shown no text since they opened, such as one where Claude Code still loads.
    public var blankTerminals: Set<TerminalID> {
        Set(blankWatches.keys)
    }

    /// Ghostty reports no output, so the screen is read until it holds text. A program that stays silent stops counting after `blankLimit`.
    private func watchFirstText(of id: TerminalID) {
        blankWatches[id] = Task { [weak self] in
            let deadline = ContinuousClock.now + Self.blankLimit
            while ContinuousClock.now < deadline {
                guard await (try? Task.sleep(for: Self.blankCheck)) != nil, let self else { return }
                if views[id]?.readText().map(Self.showsOutput) != false { break }
            }
            guard !Task.isCancelled, let self else { return }
            blankWatches[id] = nil
            onChange?(id)
        }
    }

    static let blankCheck: Duration = .milliseconds(100)
    static let blankLimit: Duration = .seconds(30)

    /// `/usr/bin/login` prints its banner before the relay attaches, and the snapshot of the session host then clears it.
    static func showsOutput(_ text: String) -> Bool {
        text.split(whereSeparator: \.isNewline).contains { line in
            line.contains { !$0.isWhitespace } && !line.hasPrefix("Last login:")
        }
    }

    public func close(_ id: TerminalID) throws(TerminalError) {
        guard let view = views.removeValue(forKey: id) else { throw .unknown(id) }
        statuses[id] = nil
        commandExits[id] = nil
        blankWatches.removeValue(forKey: id)?.cancel()
        view.removeFromSuperview()
        view.detach()
    }

    public func shutdown() {
        guard !terminating else { return }
        terminating = true
        for id in views.keys.sorted() {
            try? close(id)
        }
        runtime?.shutdown()
    }

    func liveValue(of key: SettingKey) -> SettingValue? {
        runtime.flatMap { TerminalOptions.value(of: key, in: $0.config) }
    }

    private static func write(_ values: SettingValues, themes: (any ThemeLoading)?, to url: URL) throws(TerminalError) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let imported = GhosttyThemes.writeImported(values, themes: themes, into: URL(fileURLWithPath: url.deletingPathExtension().path + "-themes"))
            try Data(TerminalOptions.file(for: values, imported: imported).utf8).write(to: url, options: .atomic)
        } catch {
            Log.terminal.error("terminal settings not written: \(String(describing: error), privacy: .private)")
            throw .settingsNotWritten
        }
    }

    public func text(of id: TerminalID) throws(TerminalError) -> String {
        guard let view = views[id] else { throw .unknown(id) }
        return view.readText() ?? ""
    }

    public func status(of id: TerminalID) -> Status? {
        statuses[id]
    }

    public func view(of id: TerminalID) -> NSView? {
        views[id]
    }

    private static func makeSurface(
        _ app: ghostty_app_t,
        view: SurfaceView,
        launch: TerminalLaunch,
        environment: [String: String],
    ) -> ghostty_surface_t? {
        var strings: [UnsafeMutablePointer<CChar>] = []
        defer { strings.forEach { free($0) } }
        func copy(_ value: String) -> UnsafePointer<CChar>? {
            guard let pointer = strdup(value) else { return nil }
            strings.append(pointer)
            return UnsafePointer(pointer)
        }

        var config = ghostty_surface_config_new()
        config.platform_tag = GHOSTTY_PLATFORM_MACOS
        config.platform = ghostty_platform_u(macos: ghostty_platform_macos_s(nsview: Unmanaged.passUnretained(view).toOpaque()))
        config.userdata = view.id.userdata
        config.scale_factor = Double(NSScreen.main?.backingScaleFactor ?? 2)
        config.working_directory = copy(launch.workingDirectory)
        config.command = launch.command.flatMap(copy)
        config.wait_after_command = true
        config.context = GHOSTTY_SURFACE_CONTEXT_WINDOW
        var variables = environment.map { ghostty_env_var_s(key: copy($0.key), value: copy($0.value)) }
        return variables.withUnsafeMutableBufferPointer { buffer in
            config.env_vars = buffer.baseAddress
            config.env_var_count = buffer.count
            return ghostty_surface_new(app, &config)
        }
    }
}

extension GhosttyTerminals: TerminalConfiguring {
    public func apply(_ values: SettingValues) throws(TerminalError) {
        guard let runtime, let settings, !terminating else { throw .unavailable }
        try Self.write(values, themes: themes, to: settings)
        try runtime.reload()
        inheritedSettings = runtime.inherited()
    }

    public func inherited(_ key: SettingKey) -> InheritedSetting {
        inheritedSettings[key] ?? InheritedSetting(value: nil, isFromGhosttyConfig: false)
    }
}

extension GhosttyTerminals: GhosttyEvents {
    func surface(for id: TerminalID) -> ghostty_surface_t? {
        views[id]?.surface
    }

    func colorSchemeChanged(_ scheme: ghostty_color_scheme_e) {
        for surface in views.values.compactMap(\.surface) {
            ghostty_surface_set_color_scheme(surface, scheme)
        }
    }

    func handle(_ event: SurfaceEvent, from id: TerminalID) {
        guard var status = statuses[id] else { return }
        var isActivity = false
        switch event {
        case let .title(title): status.title = title
        case let .workingDirectory(path): status.workingDirectory = path
        case .childExited: status.exitCode = commandExits[id]
        case let .commandFinished(code):
            commandExits[id] = code
            isActivity = true
        case .bell:
            NSSound.beep()
            isActivity = true
        case let .mouseShape(shape):
            views[id]?.setCursorShape(shape)
            return
        case let .openURL(url):
            onOpenURL?(id, url)
            return
        }
        if isActivity { onActivity?(id) }
        // A shell sets the same title at every prompt, and each change refreshes the whole window.
        guard isActivity || status != statuses[id] else { return }
        statuses[id] = status
        onChange?(id)
    }

    func requestClose(_ id: TerminalID, processAlive: Bool) {
        guard !processAlive else {
            Log.terminal.notice("ignored a close request for running terminal \(id.rawValue, privacy: .public)")
            return
        }
        onCloseRequest?(id)
    }

    func confirmPaste(_ id: TerminalID, contents: [ClipboardContent], state: ClipboardState) {
        guard let view = views[id], let window = view.window else {
            if let surface = views[id]?.surface { ghostty_surface_deny_clipboard_request(surface, state.raw) }
            return
        }
        let alert = NSAlert()
        alert.messageText = "Paste text that may run commands?"
        alert.informativeText = "The clipboard holds line breaks or control characters, so the terminal may run it at once."
        alert.addButton(withTitle: "Paste")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak view] response in
            guard let surface = view?.surface else { return }
            if response == .alertFirstButtonReturn {
                Clipboard.complete(surface, contents: contents, available: [], state: state, confirmed: true)
            } else {
                ghostty_surface_deny_clipboard_request(surface, state.raw)
            }
        }
    }
}
