import AppKit
import KelpieControl
import KelpieCore
import KelpieGit
import KelpieStore
import KelpieTerminal
import KelpieUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let registry = CommandRegistry()
    let model = WorkspaceModel()
    lazy var terminals = GhosttyTerminals()
    lazy var window = MainWindow(
        version: Self.version,
        home: NSHomeDirectory(),
        registry: registry,
        terminals: terminals,
        store: ProjectFile.resolve(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory(), variant: Self.variant.rawValue),
        worktrees: GitWorktrees { [terminals] in await terminals.shellEnvironment() },
        workspacesRoot: GitWorktrees.root(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory()),
        model: model,
    )
    private var server: ControlServer?
    private var activity: NSObjectProtocol?

    func applicationDidFinishLaunching(_: Notification) {
        AppCommands.register(in: registry, window: window)
        window.show()
        Task { await window.refreshWorktrees() }
        #if DEBUG
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Kelpie control channel")
        #endif
        server = startControlServer()
    }

    func applicationShouldTerminate(_: NSApplication) -> NSApplication.TerminateReply {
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

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { window.show() }
        return true
    }

    private func startControlServer() -> ControlServer? {
        let identity = AppIdentity(version: Self.version, pid: ProcessInfo.processInfo.processIdentifier, bundlePath: Bundle.main.bundlePath)
        let responder = ControlResponder(registry: registry, state: window, capture: window, terminals: window, identity: identity)
        do {
            let environment = ProcessInfo.processInfo.environment
            let path = try SocketPath.resolve(environment: environment, home: NSHomeDirectory(), variant: Self.variant)
            return try ControlServer.start(at: path, responder: responder)
        } catch {
            Log.control.fault("control server not started: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let marketing = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(marketing) (\(build))"
    }

    private static var variant: BuildVariant {
        #if DEBUG
            .debug
        #else
            .release
        #endif
    }
}
