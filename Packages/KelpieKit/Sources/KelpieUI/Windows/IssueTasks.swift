import KelpieCore

/// Asks trackers for the details of the issue the Issue section shows, and keeps when to ask again.
@MainActor
final class IssueTasks {
    /// Arrowing through spaces asks only for the one the user stops on.
    static let settle: Duration = .milliseconds(300)

    let trackers: [any IssueTracking]
    private(set) var details = IssueDetailsRefresh()
    private var asking: Set<IssueReference> = []
    private var settling: Task<Void, Never>?
    private var settlingReference: IssueReference?
    var onChange: (() -> Void)?

    init(trackers: [any IssueTracking]) {
        self.trackers = trackers
    }

    /// The first tracker that knows something about the branch answers for it.
    func branchIssue(_ branch: String) -> BranchIssue {
        trackers.lazy.map { $0.branchIssue(branch) }.first { $0 != .none } ?? .none
    }

    func tracker(_ id: String) -> (any IssueTracking)? {
        trackers.first { $0.id == id }
    }

    func keep(only references: Set<IssueReference>) {
        details.keep(only: references)
    }

    /// `sync()` calls this on every change, so a settling request for the same issue is left to fire.
    /// Nil cancels it, as when the section hides or the space has no issue.
    func schedule(_ reference: IssueReference?) {
        guard reference != settlingReference else { return }
        settling?.cancel()
        settling = nil
        settlingReference = nil
        guard let reference, !asking.contains(reference), details.isDue(reference, now: .now) else { return }
        settlingReference = reference
        settling = Task { [weak self] in
            guard await (try? Task.sleep(for: Self.settle)) != nil, let self else { return }
            settling = nil
            settlingReference = nil
            request(reference)
        }
    }

    /// Runs in a task of its own, so a later `schedule` never cancels a request on the wire.
    private func request(_ reference: IssueReference) {
        guard let tracker = tracker(reference.tracker), !asking.contains(reference), details.isDue(reference, now: .now) else { return }
        asking.insert(reference)
        Task {
            defer { asking.remove(reference) }
            do throws(IssueError) {
                let found = try await tracker.details(of: reference.key)
                details.apply(found, of: reference, at: .now)
            } catch {
                if details.fail(error, of: reference, at: .now) {
                    Log.jira.error("details of an issue not read: \(error.description, privacy: .public)")
                }
            }
            onChange?()
        }
    }
}
