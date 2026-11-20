import KelpieCore

enum RefreshTrigger: String, CaseIterable {
    case command, terminal, agent, worktrees, pullRequests, issues, sourceControl, tab, resize
}

/// Who asked for a window refresh and how many refreshes ran, since the last report.
struct RefreshCounts: Equatable {
    private(set) var asked: [RefreshTrigger: Int] = [:]
    private(set) var runs = 0

    mutating func ask(_ trigger: RefreshTrigger) {
        asked[trigger, default: 0] += 1
    }

    mutating func run() {
        runs += 1
    }

    var summary: String {
        let sources = RefreshTrigger.allCases.compactMap { trigger in asked[trigger].map { "\(trigger.rawValue) \($0)" } }
        return (["runs \(runs)"] + sources).joined(separator: ", ")
    }
}

@MainActor
final class WindowRefresh {
    static let reportEvery: Duration = .seconds(1)

    private(set) var counts = RefreshCounts()
    private var report: Task<Void, Never>?

    func ask(_ trigger: RefreshTrigger) {
        counts.ask(trigger)
        reportSoon()
    }

    func began() {
        counts.run()
        reportSoon()
    }

    private func reportSoon() {
        guard report == nil else { return }
        report = Task { [weak self] in
            try? await Task.sleep(for: Self.reportEvery)
            guard let self else { return }
            let summary = counts.summary
            Log.layout.debug("window refreshes: \(summary, privacy: .public)")
            counts = RefreshCounts()
            report = nil
        }
    }
}
