import Foundation
import KelpieCore

public final class GitWorktrees: WorktreeManaging {
    public static let environmentKey = "KELPIE_WORKSPACES"

    private static let readTimeout: Duration = .seconds(5)
    private static let redirects = ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR"]
    private static let notRepository: Int32 = 128

    private let environment: @Sendable () async -> [String: String]

    public init(environment: @escaping @Sendable () async -> [String: String]) {
        self.environment = environment
    }

    public static func root(environment: [String: String], home: String) -> String {
        if let override = environment[environmentKey], !override.isEmpty {
            return override
        }
        return "\(home)/kelpie/workspaces"
    }

    public func list(in folder: String) async throws(WorktreeError) -> [Worktree] {
        let result = try await git(["-C", folder, "worktree", "list", "--porcelain", "-z"], timeout: Self.readTimeout)
        guard result.status != Self.notRepository else { throw .notRepository }
        guard result.status == 0 else { throw .gitFailed }
        return WorktreeList.parse(result.output).map { worktree in
            Worktree(path: Folder.realPath(worktree.path) ?? worktree.path, head: worktree.head, branch: worktree.branch, isPrunable: worktree.isPrunable)
        }
    }

    /// A killed checkout leaves a locked half worktree behind, so the add has no timeout.
    public func add(at path: String, in folder: String) async throws(WorktreeError) {
        guard !FileManager.default.fileExists(atPath: path) else { throw .folderExists }
        let base = try await mainCommit(in: folder)
        do {
            try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        } catch {
            Log.git.error("worktree parent not created: \(String(describing: error), privacy: .private)")
            throw .folderNotCreated
        }
        let result = try await git(["-C", folder, "worktree", "add", "--detach", "--", path, base], timeout: nil)
        guard result.status == 0 else { throw .gitFailed }
    }

    private func mainCommit(in folder: String) async throws(WorktreeError) -> String {
        for branch in ["main", "master"] {
            let result = try await git(["-C", folder, "rev-parse", "--verify", "--quiet", "refs/heads/\(branch)^{commit}"], timeout: Self.readTimeout)
            switch result.status {
            case 0: return result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            case Self.notRepository: throw .notRepository
            default: continue
            }
        }
        throw .noMainBranch
    }

    private func git(_ arguments: [String], timeout: Duration?) async throws(WorktreeError) -> GitResult {
        var variables = await environment()
        for name in Self.redirects {
            variables[name] = nil
        }
        variables["GIT_TERMINAL_PROMPT"] = "0"
        let command = arguments[2]
        let result: GitResult
        do {
            result = try await GitProcess.run(arguments, environment: variables, timeout: timeout)
        } catch {
            Log.git.error("git \(command, privacy: .public) did not start: \(String(describing: error), privacy: .private)")
            throw .gitFailed
        }
        if result.timedOut {
            Log.git.error("git \(command, privacy: .public) timed out")
            throw .timedOut
        }
        if result.status != 0 {
            Log.git.info("git \(command, privacy: .public) exited \(result.status, privacy: .public): \(result.errors, privacy: .private)")
        }
        return result
    }
}

struct GitResult {
    let status: Int32
    let output: String
    let errors: String
    let timedOut: Bool
}

enum GitProcess {
    static func run(_ arguments: [String], tool: String = "git", environment: [String: String], timeout: Duration?) async throws -> GitResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [tool] + arguments
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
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
        return await GitResult(
            status: status,
            output: String(bytes: out, encoding: .utf8) ?? "",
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
