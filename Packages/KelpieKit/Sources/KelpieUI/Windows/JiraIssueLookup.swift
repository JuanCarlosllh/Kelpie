import KelpieCore

struct JiraIssueBranch: Equatable {
    let branch: String
    let summary: String?
    let note: String?
}

extension JiraTasks {
    static let setupNeeded = "add the site, email and token in Settings > Jira"
    static let notSetUp = "Jira is not set up, so the key is used as the name"

    /// A bare key that Jira cannot resolve still names the worktree, and a link that cannot be resolved fails.
    func branchName(for text: String) async throws(CommandError) -> JiraIssueBranch {
        switch JiraIssueInput.classify(text) {
        case .name: throw .invalidArguments("give a Jira issue link or key")
        case let .key(key): await branchName(for: key)
        case let .link(link): try await branchName(forLink: link)
        }
    }

    private func branchName(for key: JiraIssueKey) async -> JiraIssueBranch {
        let fallback = { (note: String) in JiraIssueBranch(branch: key.rawValue, summary: nil, note: note) }
        guard let credentials = await credentials() else { return fallback(Self.notSetUp) }
        switch await issue(key, with: credentials) {
        case let .success(issue?): return found(issue)
        case .success(nil): return fallback(Self.missing(key))
        case let .failure(error): return fallback(error.description)
        }
    }

    private func branchName(forLink link: String) async throws(CommandError) -> JiraIssueBranch {
        guard let site = account?.site else { throw .invalidArguments(Self.setupNeeded) }
        let key = try JiraIssueKey(link: link, site: site)
        guard let credentials = await credentials() else { throw .invalidArguments(Self.setupNeeded) }
        switch await issue(key, with: credentials) {
        case let .success(issue?): return found(issue)
        case .success(nil): throw .invalidArguments(Self.missing(key))
        case let .failure(error): throw .invalidArguments(error.description)
        }
    }

    private static func missing(_ key: JiraIssueKey) -> String {
        "\(key.rawValue) does not exist or you cannot see it"
    }

    /// Runs in a task of its own: a cancelled request would read as a failure.
    private func issue(_ key: JiraIssueKey, with credentials: JiraCredentials) async -> Result<JiraIssue?, JiraError> {
        let finder = finder
        return await Task { () -> Result<JiraIssue?, JiraError> in
            do throws(JiraError) {
                return try await .success(finder.issues(for: [key], with: credentials)[key])
            } catch {
                return .failure(error)
            }
        }.value
    }

    private func found(_ issue: JiraIssue) -> JiraIssueBranch {
        remember(issue)
        return JiraIssueBranch(branch: JiraBranchName.make(key: issue.key, summary: issue.summary), summary: issue.summary, note: nil)
    }
}
