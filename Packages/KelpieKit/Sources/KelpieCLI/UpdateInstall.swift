import ArgumentParser
import Foundation
import KelpieCore
import KelpieUpdate

/// What the app starts just before it quits for an update. Nobody runs it by hand.
struct UpdateInstall: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "update-install",
        abstract: "Waits for Kelpie to quit, puts a staged update in its place and opens it again.",
        shouldDisplay: false,
    )

    @Option(help: "The process id of the Kelpie that quits.") var pid: Int32
    @Option(help: "The installed app.") var app: String
    @Option(help: "The staged app that replaces it.") var staged: String
    @Flag(help: "Open the new app without bringing it to the front.") var background = false

    func run() throws {
        let appURL = URL(fileURLWithPath: app)
        guard BundleSwap.waitForExit(of: pid, timeout: BundleSwap.exitTimeout) else {
            Log.update.error("Kelpie \(pid, privacy: .public) did not quit, so the update was not installed")
            throw ExitCode.failure
        }
        let swap = BundleSwap(app: appURL, staged: URL(fileURLWithPath: staged))
        do {
            try swap.run()
        } catch {
            Log.update.error("\(error.description, privacy: .public)")
            Self.open(appURL, background: background)
            throw ExitCode.failure
        }
        Log.update.info("installed the update at \(appURL.path, privacy: .public)")
        Self.open(appURL, background: background)
        swap.cleanUp()
    }

    private static func open(_ app: URL, background: Bool) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = BundleSwap.openArguments(app: app, background: background, environment: ProcessInfo.processInfo.environment)
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            Log.update.error("could not open \(app.path, privacy: .public)")
        }
    }
}
