import Foundation

public struct ToolResult: Sendable {
    public let status: Int32
    public let output: String
    /// Stdout as the tool wrote it, for output that may not be UTF-8.
    public let data: Data
    public let errors: String
    public let timedOut: Bool
}

public enum ToolProcess {
    public static func run(
        _ arguments: [String],
        tool: String,
        environment: [String: String],
        timeout: Duration?,
        input: Data? = nil,
    ) async throws -> ToolResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [tool] + arguments
        process.environment = environment
        let feed = input.map { _ in Pipe() }
        process.standardInput = feed ?? FileHandle.nullDevice
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        let (exits, exited) = AsyncStream.makeStream(of: Int32.self)
        process.terminationHandler = { finished in
            exited.yield(finished.terminationStatus)
            exited.finish()
        }
        try process.run()
        if let feed, let input {
            let writer = feed.fileHandleForWriting
            // The tool may exit before it reads, and a write to the closed pipe must fail instead of killing Kelpie.
            _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
            DispatchQueue.global().async {
                try? writer.write(contentsOf: input)
                try? writer.close()
            }
        }

        let pid = process.processIdentifier
        let watchdog = timeout.map { timeout in
            Task { () -> Bool in
                guard await (try? Task.sleep(for: timeout)) != nil else { return false }
                kill(pid, SIGKILL)
                return true
            }
        }
        async let outputData = readToEnd(output.fileHandleForReading)
        async let errorData = readToEnd(errors.fileHandleForReading)
        let (out, err) = await (outputData, errorData)
        var status: Int32 = -1
        for await code in exits {
            status = code
        }
        watchdog?.cancel()
        return await ToolResult(
            status: status,
            output: String(bytes: out, encoding: .utf8) ?? "",
            data: out,
            errors: String(bytes: err, encoding: .utf8) ?? "",
            timedOut: watchdog?.value ?? false,
        )
    }

    /// Pipes are read on a dispatch thread, because a long checkout would block a cooperative thread.
    private static func readToEnd(_ handle: FileHandle) async -> Data {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: handle.readDataToEndOfFile())
            }
        }
    }
}
