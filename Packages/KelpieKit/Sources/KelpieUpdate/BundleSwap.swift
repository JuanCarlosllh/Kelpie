import Foundation
import KelpieCore

/// Puts a staged app where the installed one is, by renames on one volume. Session hosts that run the old files keep them,
/// because a rename leaves their inodes alone.
public struct BundleSwap: Sendable {
    public static let exitTimeout: Duration = .seconds(60)

    public let app: URL
    public let staged: URL

    public init(app: URL, staged: URL) {
        self.app = app
        self.staged = staged
    }

    /// The old app moves next to the staged one, and goes back in place when the new one cannot take it.
    public func run() throws(UpdateError) {
        let files = FileManager.default
        let previous = staged.deletingLastPathComponent().appending(path: "previous-\(app.lastPathComponent)")
        try? files.removeItem(at: previous)
        do {
            try files.moveItem(at: app, to: previous)
        } catch {
            throw .cannotInstall("the old app could not be moved aside")
        }
        do {
            try files.moveItem(at: staged, to: app)
        } catch {
            try? files.moveItem(at: previous, to: app)
            throw .cannotInstall("the new app could not be moved into place")
        }
    }

    /// Removes the staged folder, and with it the old app.
    public func cleanUp() {
        try? FileManager.default.removeItem(at: staged.deletingLastPathComponent())
    }

    /// True once `pid` has exited, false while it still runs at the deadline.
    public static func waitForExit(of pid: pid_t, timeout: Duration) -> Bool {
        let deadline = ContinuousClock.now + timeout
        while kill(pid, 0) == 0 || errno == EPERM {
            guard ContinuousClock.now < deadline else { return false }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return true
    }

    /// `open` brings the app to the front unless `background`, and hands it the `KELPIE_*` variables of a copy run by scripts/run.sh.
    public static func openArguments(app: URL, background: Bool, environment: [String: String]) -> [String] {
        let variables = environment.filter { $0.key.hasPrefix("KELPIE_") }.sorted { $0.key < $1.key }
        return (background ? ["-g"] : []) + variables.flatMap { ["--env", "\($0.key)=\($0.value)"] } + [app.path]
    }
}
