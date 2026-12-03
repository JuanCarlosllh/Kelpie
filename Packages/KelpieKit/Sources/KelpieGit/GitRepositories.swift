import Foundation
import KelpieCore

public final class GitRepositories: RepositoryCloning {
    private static let readTimeout: Duration = .seconds(5)

    private let environment: @Sendable () async -> [String: String]

    public init(environment: @escaping @Sendable () async -> [String: String]) {
        self.environment = environment
    }

    /// A clone of a large repository takes minutes, so it has no timeout, as `worktree add` has none.
    public func clone(_ url: String, to path: String) async throws(CloneError) {
        guard CloneRequest.folderName(of: url) != nil else { throw .invalidURL }
        do {
            try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        } catch {
            Log.git.error("projects folder not created: \(String(describing: error), privacy: .private)")
            throw .gitFailed
        }
        guard let result = await git(["clone", "--", url, path], timeout: nil), result.status == 0, !result.timedOut else {
            throw .gitFailed
        }
    }

    public func remote(of folder: String) async -> String? {
        guard let result = await git(["-C", folder, "remote", "get-url", "origin"], timeout: Self.readTimeout), result.status == 0 else { return nil }
        let url = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        return url.isEmpty ? nil : url
    }

    private func git(_ arguments: [String], timeout: Duration?) async -> ToolResult? {
        var variables = await environment()
        for name in GitWorktrees.redirects {
            variables[name] = nil
        }
        variables["GIT_TERMINAL_PROMPT"] = "0"
        let command = arguments.first == "-C" ? arguments[2] : arguments[0]
        do {
            let result = try await ToolProcess.run(arguments, tool: "git", environment: variables, timeout: timeout)
            if result.status != 0 {
                Log.git.info("git \(command, privacy: .public) exited \(result.status, privacy: .public): \(result.errors, privacy: .private)")
            }
            return result
        } catch {
            Log.git.error("git did not start: \(String(describing: error), privacy: .private)")
            return nil
        }
    }
}
