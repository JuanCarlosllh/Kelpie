public enum CheckOutcome: String, Codable, Sendable, CaseIterable {
    case failing, running, passed, skipped

    /// Anything GitHub adds later counts as running, so it never reads as passed.
    public init(github state: String) {
        switch state {
        case "SUCCESS", "NEUTRAL": self = .passed
        case "FAILURE", "ERROR", "TIMED_OUT", "CANCELLED", "ACTION_REQUIRED", "STARTUP_FAILURE": self = .failing
        case "SKIPPED", "STALE": self = .skipped
        default: self = .running
        }
    }

    public init(status: String, conclusion: String?) {
        self.init(github: status == "COMPLETED" ? conclusion ?? "" : status)
    }
}

public extension CheckCounts {
    mutating func add(_ outcome: CheckOutcome, count: Int = 1) {
        switch outcome {
        case .failing: failed += count
        case .running: pending += count
        case .passed: passed += count
        case .skipped: skipped += count
        }
    }
}
