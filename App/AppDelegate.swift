import AppKit
import KelpieAgents
import KelpieControl
import KelpieCore
import KelpieGit
import KelpieSession
import KelpieStore
import KelpieTerminal
import KelpieUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let registry = CommandRegistry()
    let model = WorkspaceModel()
    private lazy var settingsFile = SettingsFile.resolve(
        environment: Self.environment,
        home: NSHomeDirectory(),
        variant: Self.variant.rawValue,
    )
    private lazy var savedSettings = settingsFile.load()
    lazy var terminals = GhosttyTerminals(settings: settingsFile.ghosttyURL, values: savedSettings) {
        AgentIntegrations.environment(resources: Bundle.main.resourcePath ?? "", inherited: $0)
    }

    private lazy var settings = SettingsWindow(
        model: SettingsModel(
            values: savedSettings, store: settingsFile, terminal: terminals, files: window, reviews: window, editors: window,
            readers: markdownWidths,
        ),
        registry: registry,
    )
    private var sessions: SessionHosts?
    private lazy var changes = GitChanges { [terminals] in await terminals.shellEnvironment() }
    private let watcher = FolderEvents()
    private lazy var markdownWidths = MarkdownWidths(MarkdownWidth(values: savedSettings))
    private lazy var extensions = ExtensionHost(
        file: ExtensionFile.resolve(environment: Self.environment, home: NSHomeDirectory(), variant: Self.variant.rawValue),
        browserStore: BrowserStoreID.resolve(environment: Self.environment, variant: Self.variant.rawValue),
    )
    lazy var window = MainWindow(
        version: Self.version,
        home: NSHomeDirectory(),
        registry: registry,
        terminals: terminals,
        sessions: sessions ?? Self.sessionsOrQuit(),
        store: ProjectFile.resolve(environment: Self.environment, home: NSHomeDirectory(), variant: Self.variant.rawValue),
        layoutStore: LayoutFile.resolve(environment: Self.environment, home: NSHomeDirectory(), variant: Self.variant.rawValue),
        worktrees: GitWorktrees { [terminals] in await terminals.shellEnvironment() },
        pullRequests: GitHubPullRequests { [terminals] in await terminals.shellEnvironment() },
        workspacesRoot: GitWorktrees.root(environment: Self.environment, home: NSHomeDirectory()),
        agentIntegrations: AgentIntegrations.all,
        documentKinds: DocumentKinds.all(
            changes: changes, watcher: watcher, widths: markdownWidths, extensions: extensions,
        ),
        folders: GitFolders { [terminals] in await terminals.shellEnvironment() },
        changes: changes,
        watcher: watcher,
        model: model,
    )
    private var server: ControlServer?
    private var activity: NSObjectProtocol?

    func applicationDidFinishLaunching(_: Notification) {
        do {
            sessions = try Self.resolveSessions()
        } catch {
            Log.sessions.fault("Kelpie cannot start: \(String(describing: error), privacy: .public)")
            let alert = NSAlert()
            alert.messageText = "Kelpie cannot start"
            alert.informativeText = error.description.prefix(1).uppercased() + error.description.dropFirst() + "."
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        AppCommands.register(in: registry, window: window, settings: settings)
        window.apply(FileVisibility(values: savedSettings))
        window.apply(DiffLayout(values: savedSettings))
        window.apply(DiffOptions(values: savedSettings))
        window.apply(EditorSettings(values: savedSettings))
        window.show()
        #if DEBUG
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Kelpie control channel")
        #endif
        Task {
            extensions.onChange = { [settings] in settings.model.extensions = $0 }
            settings.model.chooseExtension = { [window] in window.chooseExtension() }
            await extensions.loadAll()
            extensions.startUpdates()
            await window.restore()
            server = startControlServer()
            await window.refreshWorktrees()
            window.startPullRequestPolling()
        }
    }

    func applicationShouldTerminate(_: NSApplication) -> NSApplication.TerminateReply {
        guard sessions != nil else { return .terminateNow }
        window.shutdownTerminals()
        guard let server else { return .terminateNow }
        self.server = nil
        // terminate(_:) may be running inside a main-queue job, so the reply must not need the main queue.
        Task.detached {
            await server.shutdown()
            CFRunLoopPerformBlock(CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue) {
                MainActor.assumeIsolated { NSApp.reply(toApplicationShouldTerminate: true) }
            }
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }
        return .terminateLater
    }

    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        if !window.isVisible { window.show() }
        return true
    }

    private func startControlServer() -> ControlServer? {
        let identity = AppIdentity(version: Self.version, pid: ProcessInfo.processInfo.processIdentifier, bundlePath: Bundle.main.bundlePath)
        let windows = AppWindows(main: window, settings: settings)
        let responder = ControlResponder(registry: registry, state: windows, capture: windows, terminals: window, identity: identity)
        do {
            let path = try SocketPath.resolve(environment: Self.environment, home: NSHomeDirectory(), variant: Self.variant)
            return try ControlServer.start(at: path, responder: responder)
        } catch {
            Log.control.fault("control server not started: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private static func resolveSessions() throws(SessionHostsError) -> SessionHosts {
        let helper = Bundle.main.url(forAuxiliaryExecutable: "kelpie-session")?.path ?? Bundle.main.bundlePath + "/Contents/MacOS/kelpie-session"
        return try SessionHosts.resolve(
            environment: Self.environment,
            home: NSHomeDirectory(),
            variant: variant.rawValue,
            executable: helper,
        )
    }

    /// The window is only built after the sessions folder is ours, so reaching this means a programming error.
    private static func sessionsOrQuit() -> SessionHosts {
        preconditionFailure("the main window was built before the sessions adapter")
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let marketing = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(marketing) (\(build))"
    }

    /// A debug app opened by login, the Dock or Finder gets no variables from scripts/run.sh, so it finds its checkout's files itself.
    private static let environment: [String: String] = {
        let given = ProcessInfo.processInfo.environment
        guard variant == .debug else { return given }
        return CheckoutEnvironment.merged(given, defaults: CheckoutEnvironment.defaults(bundle: Bundle.main.bundleURL, home: NSHomeDirectory()))
    }()

    private static var variant: BuildVariant {
        #if DEBUG
            .debug
        #else
            .release
        #endif
    }
}
