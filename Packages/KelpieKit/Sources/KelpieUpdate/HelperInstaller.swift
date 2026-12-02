import Foundation
import KelpieCore

/// Starts the bundled `kelpie update-install`, which waits for this process to quit, swaps the apps and opens the new one.
public struct HelperInstaller: UpdateInstalling {
    private let installation: UpdateInstallation

    public init(_ installation: UpdateInstallation) {
        self.installation = installation
    }

    public func install(_ update: StagedUpdate, inBackground: Bool) throws(UpdateError) {
        let process = Process()
        process.executableURL = installation.app.appending(path: "Contents/Helpers/kelpie")
        process.arguments = Self.arguments(pid: getpid(), app: installation.app, staged: update.app, inBackground: inBackground)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw .cannotInstall("the kelpie helper did not start")
        }
    }

    public static func arguments(pid: pid_t, app: URL, staged: URL, inBackground: Bool) -> [String] {
        ["update-install", "--pid", String(pid), "--app", app.path, "--staged", staged.path] + (inBackground ? ["--background"] : [])
    }
}
