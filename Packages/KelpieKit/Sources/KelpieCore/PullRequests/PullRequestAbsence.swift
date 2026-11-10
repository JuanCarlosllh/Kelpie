/// Why a space shows no pull request in the inspector.
public enum PullRequestAbsence: Equatable, Sendable {
    case scratchpad
    case orchestrator
    case noBranch
    /// The sidebar has not asked GitHub about this branch yet.
    case looking
    /// Also a repository outside github.com, which is never asked.
    case noPullRequest
    case unavailable(PullRequestError)

    public var reason: String {
        switch self {
        case .scratchpad: "scratchpad"
        case .orchestrator: "orchestrator"
        case .noBranch: "noBranch"
        case .looking: "looking"
        case .noPullRequest: "noPullRequest"
        case .unavailable: "unavailable"
        }
    }

    public var message: String {
        switch self {
        case .scratchpad: "The Scratchpad has no pull request."
        case .orchestrator: "The Orchestrator has no pull request."
        case .noBranch: "This space is not on a branch."
        case .looking: "Looking for a pull request…"
        case .noPullRequest: "This branch has no pull request on GitHub."
        case let .unavailable(error): error.description
        }
    }
}
