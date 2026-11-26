public protocol PullRequestFinding: Sendable {
    /// The current pull request of each branch that has one, and of each head branch that starts with a prefix, keyed by branch.
    func pullRequests(for branches: [String], headPrefixes: [String], in folder: String) async throws(PullRequestError) -> [String: PullRequest]
    func threads(of ids: [String]) async throws(PullRequestError) -> [String: ReviewThreadTally]
    /// Fails when GitHub no longer shows the pull request.
    func activity(of id: String) async throws(PullRequestError) -> PullRequestActivity
    /// The pull requests and issues that conversations link to. One GitHub cannot show is left out.
    func items(_ numbers: [GitHubNumber]) async throws(PullRequestError) -> [GitHubNumber: GitHubItem]
}

public extension PullRequestFinding {
    func pullRequests(for branches: [String], in folder: String) async throws(PullRequestError) -> [String: PullRequest] {
        try await pullRequests(for: branches, headPrefixes: [], in: folder)
    }
}

public enum PullRequestError: Error, Equatable, CustomStringConvertible {
    case ghMissing
    case notAuthenticated
    case failed
    case timedOut

    public var description: String {
        switch self {
        case .ghMissing: "gh is not installed"
        case .notAuthenticated: "gh is not signed in, run gh auth login"
        case .failed: "gh failed, see scripts/logs.sh"
        case .timedOut: "gh did not answer in time"
        }
    }
}
