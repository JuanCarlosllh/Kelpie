import AppKit
import KelpieAgents
import KelpieControl
import KelpieCore
import KelpieGit
import KelpieJira
import KelpieSession
import KelpieStore
import KelpieTerminal
import KelpieThemes
import KelpieUI
import KelpieUpdate
import KelpieUsage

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
    private lazy var themeFolder = ThemeFolder.resolve(environment: Self.environment, home: NSHomeDirectory(), variant: Self.variant.rawValue)
    lazy var terminals = GhosttyTerminals(settings: settingsFile.ghosttyURL, values: savedSettings, themes: themeFolder) {
        AgentIntegrations.environment(resources: Bundle.main.resourcePath ?? "", inherited: $0)
    }

    private lazy var settings = SettingsWindow(
        model: SettingsModel(
            values: savedSettings, store: settingsFile, terminal: terminals, files: window, reviews: window, editors: window,
            readers: markdownWidths, icons: dockIcon, secrets: secrets, jira: window, workers: window, themeStore: themeFolder, themeImporter: ThemeDownloads(),
            usage: window,
            sidebar: window,
        ),
        registry: registry,
    )
    private let secrets = KeychainSecrets()
    private var sessions: SessionHosts?
    private lazy var changes = GitChanges { [terminals] in await terminals.shellEnvironment() }
    private let watcher = FolderEvents()
    private lazy var markdownWidths = MarkdownWidths(MarkdownWidth(values: savedSettings))
    private let dockIcon = DockIcon()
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
        jira: JiraCloud(),
        secrets: secrets,
        workspacesRoot: GitWorktrees.root(environment: Self.environment, home: NSHomeDirectory()),
        agentIntegrations: AgentIntegrations.all,
        documentKinds: DocumentKinds.all(
            changes: changes, watcher: watcher, widths: markdownWidths, extensions: extensions,
        ),
        folders: GitFolders { [terminals] in await terminals.shellEnvironment() },
        disk: DiskFiles(),
        changes: changes,
        watcher: watcher,
        model: model,
    )
    private lazy var orchestrator = OrchestratorFolder(
        folder: Self.orchestratorFolder,
        workflows: OrchestratorFolder.resolveWorkflows(environment: Self.environment, home: NSHomeDirectory()),
        socket: Self.orchestratorSocket?.value ?? "",
        command: { [settings] in
            ClaudeCode.orchestratorCommand(
                program: Self.claude, resources: Bundle.main.resourcePath ?? "", workflows: OrchestratorFolder.workflowsPlugin(in: Self.orchestratorFolder),
                skipsPermissions: OrchestratorPermissions.skipped(settings.model.values),
            )
        },
        tools: Bundle.main.bundlePath + "/Contents/Helpers",
        worker: { [settings] in
            ClaudeCode.workerCommand(
                program: Self.claude, agent: $0, resources: Bundle.main.resourcePath, skipsPermissions: WorkerPermissions.skipped(settings.model.values),
            )
        },
    )
    private let workerEvents = WorkerEvents()
    private var server: ControlServer?
    private var orchestratorServer: ControlServer?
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
        useAgents()
        window.apply(FileVisibility(values: savedSettings))
        window.apply(DiffLayout(values: savedSettings))
        window.apply(DiffOptions(values: savedSettings))
        window.apply(WorkerPlacement(values: savedSettings))
        window.apply(WorkerCap(values: savedSettings))
        window.apply(SidebarSearchVisibility(values: savedSettings))
        model.themes = themeFolder
        window.apply(EditorSettings(values: savedSettings, catalog: ThemeCatalog(extensions: themeFolder.extensions())))
        dockIcon.apply(AppIconStyle(values: savedSettings))
        window.onJiraProblem = { [weak settings] in settings?.model.showJiraProblem($0) }
        window.apply(JiraAccount(values: savedSettings))
        startClaudeUsage()
        let notifications = WaitingNotifications(open: { [window] in window.openWaiting($0) }, act: { [window] in window.act(on: $0, $1) })
        window.notifyWaiting(through: notifications) { [settings] in
            WaitingNotices.isOn(settings.model.values)
        }
        window.show()
        #if DEBUG
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Kelpie control channel")
        #endif
        // A resumed orchestrator can call kelpie while its tab is restored.
        orchestratorServer = startOrchestratorServer()
        Task {
            extensions.onChange = { [settings] in settings.model.extensions = $0 }
            settings.model.chooseExtension = { [window] in window.chooseExtension() }
            await extensions.loadAll()
            extensions.startUpdates()
            await window.restore()
            server = startControlServer()
            await window.refreshWorktrees()
            window.startPullRequestPolling()
            startUpdates()
        }
    }

    private func startClaudeUsage() {
        let sessionFiles = ClaudeSessionFiles { [terminals] in await terminals.shellEnvironment() }
        window.startClaudeUsage(
            ClaudeUsageAPI { [terminals] in await terminals.shellEnvironment() },
            history: UsageHistoryFile.resolve(environment: Self.environment, home: NSHomeDirectory(), variant: Self.variant.rawValue),
            activity: sessionFiles,
            visibility: ClaudeUsageVisibility(values: savedSettings),
        )
        window.startSessionTokens(sessionFiles)
    }

    func applicationShouldTerminate(_: NSApplication) -> NSApplication.TerminateReply {
        guard sessions != nil else { return .terminateNow }
        window.shutdownTerminals()
        let server = server
        let orchestratorServer = orchestratorServer
        guard server != nil || orchestratorServer != nil else { return .terminateNow }
        self.server = nil
        self.orchestratorServer = nil
        // terminate(_:) may be running inside a main-queue job, so the reply must not need the main queue.
        Task.detached {
            await orchestratorServer?.shutdown()
            await server?.shutdown()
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

    /// `make smoke` points the transcripts at a folder of its own, so it never reads or writes the user's Claude Code folder.
    private func makeTranscripts() -> ClaudeTranscripts {
        let configOverride = Self.environment[ClaudeTranscripts.configOverrideKey].flatMap { $0.isEmpty ? nil : $0 }
        return ClaudeTranscripts { [terminals] in
            var environment = await terminals.shellEnvironment()
            if let configOverride { environment["CLAUDE_CONFIG_DIR"] = configOverride }
            return environment
        }
    }

    private func useAgents() {
        let transcripts = makeTranscripts()
        window.useOrchestrator(
            orchestrator,
            workers: WorkerFile.resolve(environment: Self.environment, home: NSHomeDirectory(), variant: Self.variant.rawValue),
            transcripts: transcripts,
            events: workerEvents,
            repositories: GitRepositories { [terminals] in await terminals.shellEnvironment() },
        )
        let images = ImageFolder.resolve(environment: Self.environment, home: NSHomeDirectory(), variant: Self.variant.rawValue)
        window.useConversations(ConversationTools(
            transcripts: transcripts,
            command: { [settings] in
                ClaudeCode.conversationCommand(
                    program: Self.claude, images: images.path, skipsPermissions: ConversationPermissions.skipped(settings.model.values),
                )
            },
            images: images,
        ))
    }

    /// Only orchestration commands answer here, so the orchestrator's terminal never reaches the rest of the registry.
    private func startOrchestratorServer() -> ControlServer? {
        guard let path = Self.orchestratorSocket else { return nil }
        let identity = AppIdentity(version: Self.version, pid: ProcessInfo.processInfo.processIdentifier, bundlePath: Bundle.main.bundlePath)
        let responder = OrchestratorResponder(
            registry: registry, identity: identity, commands: Set(CommandDescriptor.orchestration.map(\.id)), events: workerEvents,
        )
        do {
            return try ControlServer.start(at: path, responder: responder)
        } catch {
            Log.orchestrator.fault("orchestrator socket not started: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private static let orchestratorFolder = OrchestratorFolder.resolve(environment: environment, home: NSHomeDirectory(), variant: variant.rawValue)

    private static var orchestratorSocket: SocketPath? {
        (try? SocketPath.resolve(environment: environment, home: NSHomeDirectory(), variant: variant))?.orchestrator
    }

    /// `make smoke` points this at a script, so the orchestrator, its workers and new conversations need no Claude login there.
    private static var claude: String {
        environment[ClaudeCode.programKey].flatMap { $0.isEmpty ? nil : $0 } ?? "claude"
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

extension AppDelegate {
    private func startUpdates() {
        switch UpdateInstallation.current(.main) {
        case let .success(installation) where Self.variant == .release:
            window.startUpdates(GitHubReleases(installation), installer: HelperInstaller(installation), current: installation.version) { [settings] in
                UpdateRefresh.isAutomatic(settings.model.values)
            }
        case .success:
            window.updatesUnavailable(.unavailable("a debug build does not update itself"))
        case let .failure(error):
            Log.update.info("no automatic updates: \(error.description, privacy: .public)")
            window.updatesUnavailable(error)
        }
    }
}
