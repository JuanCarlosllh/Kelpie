/// Where a status sits in the workflow, as every tracker groups its statuses.
public enum IssueStatusCategory: String, Codable, Sendable {
    case toDo
    case inProgress
    case done
    case unknown

    /// Jira names the categories `new`, `indeterminate` and `done`.
    public init(key: String) {
        switch key {
        case "new": self = .toDo
        case "indeterminate": self = .inProgress
        case "done": self = .done
        default: self = .unknown
        }
    }
}
