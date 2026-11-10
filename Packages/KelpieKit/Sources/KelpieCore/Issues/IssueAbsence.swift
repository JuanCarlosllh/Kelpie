/// Why a space shows no issue in the inspector.
public enum IssueAbsence: Equatable, Sendable {
    case scratchpad
    case orchestrator
    case noBranch
    case noIssue
    case notConfigured(message: String, settings: String)
    case looking
    case unavailable(String)

    public var reason: String {
        switch self {
        case .scratchpad: "scratchpad"
        case .orchestrator: "orchestrator"
        case .noBranch: "noBranch"
        case .noIssue: "noIssue"
        case .notConfigured: "notConfigured"
        case .looking: "looking"
        case .unavailable: "unavailable"
        }
    }

    public var message: String {
        switch self {
        case .scratchpad: "The Scratchpad has no issue."
        case .orchestrator: "The Orchestrator has no issue."
        case .noBranch: "This space is not on a branch."
        case .noIssue: "This branch names no issue. Start a branch name with an issue key, such as ACME-12/fix-login."
        case let .notConfigured(message, _): message
        case .looking: "Looking for the issue…"
        case let .unavailable(message): message
        }
    }
}
