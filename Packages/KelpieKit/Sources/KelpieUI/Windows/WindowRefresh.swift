import Foundation
import KelpieCore

enum RefreshTrigger: String, CaseIterable {
    case command, terminal, agent, worktrees, pullRequests, issues, sourceControl, tab, resize
}

/// Who asked for a window refresh, how many refreshes ran and how long they took, since the last report.
struct RefreshCounts: Equatable {
    private(set) var asked: [RefreshTrigger: Int] = [:]
    private(set) var runs = 0
    private(set) var spent: Duration = .zero

    mutating func ask(_ trigger: RefreshTrigger) {
        asked[trigger, default: 0] += 1
    }

    mutating func run(taking time: Duration = .zero) {
        runs += 1
        spent += time
    }

    var summary: String {
        let sources = RefreshTrigger.allCases.compactMap { trigger in asked[trigger].map { "\(trigger.rawValue) \($0)" } }
        let milliseconds = Double(spent.components.attoseconds) / 1e15 + Double(spent.components.seconds) * 1000
        return (["runs \(runs) in \(String(format: "%.1f", milliseconds)) ms"] + sources).joined(separator: ", ")
    }
}

/// Events can come many times a frame, so those that ask within `interval` of the last refresh share the next one.
@MainActor
final class WindowRefresh {
    static let reportEvery: Duration = .seconds(1)
    static let interval: Duration = .milliseconds(33)

    var run: (() -> Void)?
    private(set) var counts = RefreshCounts()
    private(set) var isPending = false
    private var lastRun: ContinuousClock.Instant?
    private var report: Task<Void, Never>?

    func ask(_ trigger: RefreshTrigger) {
        counts.ask(trigger)
        reportSoon()
    }

    func schedule(_ trigger: RefreshTrigger) {
        ask(trigger)
        guard !isPending else { return }
        isPending = true
        let wait = Self.wait(since: lastRun, at: .now)
        Task { [weak self] in
            if wait > .zero { try? await Task.sleep(for: wait) }
            self?.flush()
        }
    }

    static func wait(since lastRun: ContinuousClock.Instant?, at now: ContinuousClock.Instant) -> Duration {
        lastRun.map { max(.zero, $0 + interval - now) } ?? .zero
    }

    /// Whoever reads what a refresh writes runs the pending one first.
    func flush() {
        guard isPending else { return }
        isPending = false
        run?()
    }

    func began() {
        isPending = false
        lastRun = .now
    }

    func ended() {
        counts.run(taking: lastRun.map { .now - $0 } ?? .zero)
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
