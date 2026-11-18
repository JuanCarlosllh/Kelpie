import AppKit
import KelpieCore
import Observation

@MainActor
@Observable
final class ClaudeUsageTasks {
    private static let tick: Duration = .seconds(60)
    private static let activityAge: TimeInterval = 300

    private(set) var refresh = ClaudeUsageRefresh()
    private(set) var isAsking = false
    private(set) var history = UsageHistory()
    private(set) var activity: ClaudeActivity?
    private(set) var isReadingActivity = false
    var visibility = ClaudeUsageVisibility()
    var tab = UsageTab.now
    @ObservationIgnored private var finder: (any ClaudeUsageFinding)?
    @ObservationIgnored private var store: (any UsageHistoryStoring)?
    @ObservationIgnored private var reader: (any ClaudeActivityReading)?
    @ObservationIgnored private var activityRead: Date?
    @ObservationIgnored private var poll: Task<Void, Never>?
    @ObservationIgnored private var activation: NSObjectProtocol?

    var usage: ClaudeUsage? {
        refresh.usage
    }

    /// Nobody sees the toolbar of a hidden window or an app in the background, so those ticks are skipped.
    func start(
        finder: any ClaudeUsageFinding, history store: (any UsageHistoryStoring)? = nil, activity reader: (any ClaudeActivityReading)? = nil,
        isSeen: @escaping @MainActor () -> Bool,
    ) {
        self.finder = finder
        self.store = store
        self.reader = reader
        history = store?.load() ?? UsageHistory()
        poll?.cancel()
        poll = Task { [weak self] in
            await self?.ask()
            while await (try? Task.sleep(for: Self.tick)) != nil {
                guard let self else { return }
                if isSeen() { await ask() }
            }
        }
        activation = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.askSoon() }
        }
    }

    /// `asked` is true when the user asked, which allows a sooner read than the poll.
    func ask(asked: Bool = false) async {
        guard let finder, visibility.isShown, !isAsking, refresh.isDue(now: .now, asked: asked) else { return }
        isAsking = true
        defer { isAsking = false }
        do throws(ClaudeUsageError) {
            let usage = try await finder.usage()
            refresh.apply(usage, at: .now, date: .now)
            history.record(usage, at: .now)
            store?.save(history)
        } catch {
            if refresh.fail(error, at: .now) {
                Log.usage.error("Claude usage not read: \(error.description, privacy: .public)")
            }
        }
    }

    func askSoon(asked: Bool = false) {
        Task { await ask(asked: asked) }
    }

    /// The session files are large, so they are read again at most every few minutes, and only for the Activity tab.
    func readActivity(now: Date = .now, place: @escaping (String) -> ClaudeActivity.Place) async {
        guard let reader, !isReadingActivity else { return }
        if let activityRead, now.timeIntervalSince(activityRead) < Self.activityAge { return }
        isReadingActivity = true
        defer { isReadingActivity = false }
        let uses = await reader.uses(since: now.addingTimeInterval(-Double(ClaudeActivity.gridDays) * 24 * 3600))
        let weekStart = usage?.week.flatMap { UsagePace($0, period: .week, now: now)?.start } ?? now.addingTimeInterval(-UsagePeriod.week.length)
        activity = ClaudeActivity(uses: uses, since: weekStart, calendar: .current, place: place)
        activityRead = now
    }

    /// The aliases at once without a reader, and the last two weeks of session files with one.
    func modelSuggestions(now: Date = .now) async -> [String] {
        let uses = await reader?.uses(since: now.addingTimeInterval(-14 * 24 * 3600)) ?? []
        return ClaudeModels.suggestions(recent: uses)
    }

    func snapshot(popover: Int?) -> ClaudeUsageSnapshot {
        ClaudeUsageSnapshot(
            isShown: visibility.isShown, usage: refresh.usage, updatedAt: refresh.updatedAt, problem: refresh.error?.description, popover: popover,
            tab: tab, samples: history.samples.count, activity: activity?.projects,
        )
    }
}
