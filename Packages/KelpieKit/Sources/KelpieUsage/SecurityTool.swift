import Foundation
import KelpieCore

/// Claude Code writes its item with `/usr/bin/security`, which puts that tool on the item's access list.
/// Reading through it shows no Keychain prompt, even after a rebuild changes Kelpie's own signature.
enum SecurityTool {
    static let path = "/usr/bin/security"
    static let timeout: Duration = .seconds(10)
    /// errSecItemNotFound as the tool reports it.
    static let notFound: Int32 = 44

    static func password(service: String, account: String) async throws(ClaudeUsageError) -> Data {
        let result: (status: Int32, output: Data)
        do {
            result = try await run(["find-generic-password", "-s", service, "-a", account, "-w"])
        } catch {
            Log.usage.error("security did not start")
            throw .notSignedIn
        }
        guard result.status == 0 else {
            if result.status != notFound { Log.usage.error("security exited \(result.status, privacy: .public)") }
            throw .notSignedIn
        }
        return result.output
    }

    private static func run(_ arguments: [String]) async throws -> (status: Int32, output: Data) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let output = Pipe()
        process.standardOutput = output
        let (exits, exited) = AsyncStream.makeStream(of: Int32.self)
        process.terminationHandler = { finished in
            exited.yield(finished.terminationStatus)
            exited.finish()
        }
        try process.run()
        let pid = process.processIdentifier
        let watchdog = Task {
            guard await (try? Task.sleep(for: timeout)) != nil else { return }
            kill(pid, SIGKILL)
        }
        let data = await readToEnd(output.fileHandleForReading)
        var status: Int32 = -1
        for await code in exits {
            status = code
        }
        watchdog.cancel()
        return (status, data)
    }

    private static func readToEnd(_ handle: FileHandle) async -> Data {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: (try? handle.readToEnd()) ?? Data())
            }
        }
    }
}
