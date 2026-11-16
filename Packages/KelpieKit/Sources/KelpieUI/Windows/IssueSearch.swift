import AppKit
import KelpieCore

/// Searches a tracker as the user types: the latest text wins, and only while the app is active.
@MainActor
final class IssueSearch {
    static let settle: Duration = .milliseconds(300)

    private let tracker: any IssueTracking
    private let settle: Duration
    private let isActive: @MainActor () -> Bool
    private let activation: @MainActor () async -> Void
    private var latest = 0

    init(
        tracker: any IssueTracking,
        settle: Duration = IssueSearch.settle,
        isActive: @escaping @MainActor () -> Bool = { NSApp.isActive },
        activation: @escaping @MainActor () async -> Void = IssueSearch.nextActivation,
    ) {
        self.tracker = tracker
        self.settle = settle
        self.isActive = isActive
        self.activation = activation
    }

    /// Nil when the caller was cancelled or a newer search started, so a stale reply never reaches the list.
    func search(_ text: String) async -> Result<[IssueSuggestion], IssueError>? {
        latest += 1
        let started = latest
        guard await (try? Task.sleep(for: settle)) != nil else { return nil }
        while !isActive() {
            await activation()
            guard !Task.isCancelled, started == latest else { return nil }
        }
        guard started == latest else { return nil }
        let tracker = tracker
        let outcome = await Task { () -> Result<[IssueSuggestion], IssueError> in
            do throws(IssueError) { return try await .success(tracker.search(text)) } catch { return .failure(error) }
        }.value
        return started == latest && !Task.isCancelled ? outcome : nil
    }

    static func nextActivation() async {
        for await _ in NotificationCenter.default.notifications(named: NSApplication.didBecomeActiveNotification) {
            return
        }
    }
}
