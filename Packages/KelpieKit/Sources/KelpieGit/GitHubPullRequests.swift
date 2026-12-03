import Foundation
import KelpieCore
import Synchronization

/// Asks GitHub through `gh`, which owns the credential, so no token ever enters Kelpie.
public final class GitHubPullRequests: PullRequestFinding {
    private static let timeout: Duration = .seconds(15)
    private static let redirects = ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR"]

    private let environment: @Sendable () async -> [String: String]
    /// The status runs of each pull request's head commit, by pull request ID.
    private let runs = Mutex<[String: [String: StatusRun]]>([:])
    /// GitHub's emoji table, read once a comment needs it. Nil until a read succeeds.
    private let emoji = Mutex<[String: String]?>(nil)

    public init(environment: @escaping @Sendable () async -> [String: String]) {
        self.environment = environment
    }

    public func pullRequests(
        for branches: [String], headPrefixes: [String], in folder: String,
    ) async throws(PullRequestError) -> [String: PullRequest] {
        guard !branches.isEmpty, let repository = try await origin(of: folder) else { return [:] }
        let output = try await gh(PullRequestQuery.arguments(repository: repository, branches: branches, headPrefixes: headPrefixes))
        return try PullRequestResponse.decode(output, branches: branches, headPrefixes: headPrefixes)
    }

    public func threads(of ids: [String]) async throws(PullRequestError) -> [String: ReviewThreadTally] {
        guard !ids.isEmpty else { return [:] }
        return try await PullRequestResponse.threads(gh(PullRequestQuery.threadArguments(ids: ids)))
    }

    public func activity(of id: String) async throws(PullRequestError) -> PullRequestActivity {
        let reply = try await PullRequestActivityResponse.decode(gh(PullRequestActivityQuery.arguments(id: id), acceptsPartialReply: true))
        let runs = await statusRuns(of: reply, pullRequest: id)
        return await reply.activity(timedBy: runs, emoji: emoji(of: reply.activity.comments))
    }

    public func items(_ numbers: [GitHubNumber]) async throws(PullRequestError) -> [GitHubNumber: GitHubItem] {
        guard !numbers.isEmpty else { return [:] }
        return try await GitHubItemResponse.decode(gh(GitHubItemQuery.arguments(numbers), acceptsPartialReply: true), numbers: numbers)
    }

    /// Only the names the comments use, so the activity stays small. Without the table the shortcodes stay as typed.
    private func emoji(of comments: [PullRequestComment]) async -> [String: String] {
        let names = comments.reduce(into: Set<String>()) { $0.formUnion(GitHubEmoji.shortcodes(in: $1.body)) }
        guard !names.isEmpty else { return [:] }
        if let known = emoji.withLock({ $0 }) { return known.filter { names.contains($0.key) } }
        do throws(PullRequestError) {
            let table = try await GitHubEmoji.table(gh(GitHubEmoji.arguments))
            emoji.withLock { $0 = table }
            return table.filter { names.contains($0.key) }
        } catch {
            Log.git.debug("emoji table not read: \(error.description, privacy: .public)")
            return [:]
        }
    }

    /// A finished status never changes, so its history is asked again only when a status ends at a new time.
    private func statusRuns(of reply: ActivityReply, pullRequest id: String) async -> [String: StatusRun] {
        let known = runs.withLock { $0[id] ?? [:] }
        guard !reply.isTimed(by: known), let repository = reply.repository, let commit = reply.commit else { return known }
        do throws(PullRequestError) {
            let fetched = try await CommitStatusHistory.runs(gh(CommitStatusHistory.arguments(repository: repository, commit: commit)))
            runs.withLock { $0[id] = fetched }
            return fetched
        } catch {
            Log.git.debug("status history not read: \(error.description, privacy: .public)")
            return known
        }
    }

    /// A folder without an origin, or outside git, has no pull requests.
    private func origin(of folder: String) async throws(PullRequestError) -> GitHubRepository? {
        let result = try await run("git", ["-C", folder, "remote", "get-url", "origin"])
        guard result.status == 0 else { return nil }
        return GitHubRepository(remote: result.output)
    }

    /// Standard output is never logged: it holds titles of private repositories.
    /// gh exits 1 when GitHub answers with errors beside its data, so a partial reply leaves the decoder to judge.
    private func gh(_ arguments: [String], acceptsPartialReply: Bool = false) async throws(PullRequestError) -> String {
        let result = try await run("gh", arguments)
        guard result.status != 0 else { return result.output }
        Log.git.debug("gh exited \(result.status, privacy: .public): \(result.errors, privacy: .private)")
        guard acceptsPartialReply, result.status == 1, !result.output.isEmpty else { throw PullRequestError(status: result.status) }
        return result.output
    }

    private func run(_ tool: String, _ arguments: [String]) async throws(PullRequestError) -> ToolResult {
        var variables = await environment()
        for name in Self.redirects {
            variables[name] = nil
        }
        variables["GIT_TERMINAL_PROMPT"] = "0"
        variables["GH_PROMPT_DISABLED"] = "1"
        variables["GH_NO_UPDATE_NOTIFIER"] = "1"
        let result: ToolResult
        do {
            result = try await ToolProcess.run(arguments, tool: tool, environment: variables, timeout: Self.timeout)
        } catch {
            Log.git.error("\(tool, privacy: .public) did not start: \(String(describing: error), privacy: .private)")
            throw .failed
        }
        guard !result.timedOut else { throw .timedOut }
        return result
    }
}
