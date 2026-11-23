import Darwin
import Foundation
import KelpieCore

enum LoginEnvironment {
    static let shellState: Set = ["PWD", "OLDPWD", "SHLVL", "_", "TERM", "TERMINFO", "COLORTERM", "TERM_PROGRAM", "TERM_PROGRAM_VERSION"]
    private static let marker = Data("KELPIE-ENV\0".utf8)

    static var userShell: String {
        guard let entry = getpwuid(getuid()), let shell = entry.pointee.pw_shell else { return "/bin/zsh" }
        return String(cString: shell)
    }

    static func resolve(
        shell: String,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        timeout: Duration = .seconds(3),
    ) async -> [String: String]? {
        let started = ContinuousClock.now
        let process = Process()
        process.executableURL = URL(fileURLWithPath: shell)
        process.arguments = ["-l", "-i", "-c", #"/usr/bin/printf 'KELPIE-ENV\0'; /usr/bin/env -0"#]
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let output = Pipe()
        process.standardOutput = output
        do {
            try process.run()
        } catch {
            Log.terminal.warning("login shell environment not imported: the shell did not start")
            return nil
        }

        let collector = OutputCollector()
        let data = await withCheckedContinuation { continuation in
            collector.start(continuation)
            output.fileHandleForReading.readabilityHandler = { handle in
                let chunk = handle.availableData
                if chunk.isEmpty { collector.finish(timedOut: false) } else { collector.append(chunk) }
            }
            Task {
                try? await Task.sleep(for: timeout)
                collector.finish(timedOut: true)
            }
        }
        output.fileHandleForReading.readabilityHandler = nil
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }

        guard let data, let start = data.range(of: marker)?.upperBound else {
            Log.terminal.warning("login shell environment not imported after \(started.duration(to: .now), privacy: .public)")
            return nil
        }
        let variables = parse(data[start...])
        Log.terminal.info("imported \(variables.count) login variables in \(started.duration(to: .now), privacy: .public)")
        return variables
    }

    static func childEnvironment(login: [String: String]?, launch: [String: String], orchestrator: OrchestratorAccess? = nil) -> [String: String] {
        var environment = (login ?? [:]).filter { !shellState.contains($0.key) }.merging(launch) { _, new in new }
        for key in [
            "KELPIE_SOCKET",
            "KELPIE_PROJECTS",
            "KELPIE_WORKSPACES",
            "KELPIE_SESSIONS",
            "KELPIE_LAYOUT",
            "KELPIE_SETTINGS",
            "KELPIE_THEMES",
            "KELPIE_EXTENSIONS",
            "KELPIE_BROWSER_STORE",
            "KELPIE_ORCHESTRATOR",
            "KELPIE_CLAUDE",
            "KELPIE_WORKERS",
            "KELPIE_WORKFLOWS",
            "KELPIE_CONVERSATION_IMAGES",
            "KELPIE_CLAUDE_CONFIG",
        ] {
            environment[key] = ""
        }
        if let orchestrator {
            environment["KELPIE_SOCKET"] = orchestrator.socket
            environment["PATH"] = orchestrator.tools + ":" + (environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")
        }
        return environment
    }

    private static func parse(_ data: Data) -> [String: String] {
        var variables: [String: String] = [:]
        for entry in data.split(separator: 0) {
            guard let pair = String(data: Data(entry), encoding: .utf8), let equals = pair.firstIndex(of: "=") else { continue }
            let key = String(pair[..<equals])
            guard key.wholeMatch(of: /[A-Za-z_][A-Za-z0-9_]*/) != nil else { continue }
            variables[key] = String(pair[pair.index(after: equals)...])
        }
        return variables
    }
}

private final class OutputCollector: @unchecked Sendable {
    // Guarded by `lock`, because the pipe handler and the timeout run on different queues.
    private let lock = NSLock()
    private var data = Data()
    private var continuation: CheckedContinuation<Data?, Never>?

    func start(_ continuation: CheckedContinuation<Data?, Never>) {
        lock.withLock { self.continuation = continuation }
    }

    func append(_ chunk: Data) {
        lock.withLock { data.append(chunk) }
    }

    func finish(timedOut: Bool) {
        let resumed = lock.withLock { () -> (CheckedContinuation<Data?, Never>, Data?)? in
            guard let continuation else { return nil }
            self.continuation = nil
            return (continuation, timedOut ? nil : data)
        }
        resumed.map { $0.0.resume(returning: $0.1) }
    }
}
