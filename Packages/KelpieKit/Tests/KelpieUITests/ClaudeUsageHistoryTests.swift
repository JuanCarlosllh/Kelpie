import Foundation
import KelpieCore
@testable import KelpieUI
import Synchronization
import Testing

@MainActor
final class KeptHistory: UsageHistoryStoring {
    var saved: UsageHistory

    init(_ history: UsageHistory = UsageHistory()) {
        saved = history
    }

    func load() -> UsageHistory {
        saved
    }

    func save(_ history: UsageHistory) {
        saved = history
    }
}

final class FakeActivity: ClaudeActivityReading {
    private let reads = Mutex(0)
    let uses: [TokenUse]

    init(_ uses: [TokenUse]) {
        self.uses = uses
    }

    var count: Int {
        reads.withLock { $0 }
    }

    func uses(since _: Date) async -> [TokenUse] {
        reads.withLock { $0 += 1 }
        return uses
    }
}

@MainActor
struct ClaudeUsageHistoryTests {
    private let usage = ClaudeUsage(session: UsageWindow(fraction: 0.3, resetsAt: nil), week: UsageWindow(fraction: 0.1, resetsAt: nil))

    @Test func eachReadIsSavedToTheHistory() async {
        let store = KeptHistory()
        let tasks = ClaudeUsageTasks()
        tasks.start(finder: FakeUsage([.success(usage)]), history: store) { false }
        for _ in 0 ..< 200 where store.saved.samples.isEmpty {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(store.saved.samples.map(\.session) == [0.3])
        #expect(tasks.snapshot(popover: nil).samples == 1)
    }

    @Test func activityIsReadAgainOnlyAfterAFewMinutes() async {
        let reader = FakeActivity([TokenUse(hour: .now, folder: "/w/kelpie", model: "claude-opus-5-5", tokens: 40)])
        let tasks = ClaudeUsageTasks()
        tasks.start(finder: FakeUsage([.failure(.notSignedIn)]), activity: reader) { false }
        let now = Date.now
        await tasks.readActivity(now: now) { _ in "Kelpie" }
        await tasks.readActivity(now: now.addingTimeInterval(60)) { _ in "Kelpie" }
        #expect(reader.count == 1)
        #expect(tasks.snapshot(popover: nil).activity == [ClaudeActivity.Share(name: "Kelpie", tokens: 40)])
        await tasks.readActivity(now: now.addingTimeInterval(400)) { _ in "Kelpie" }
        #expect(reader.count == 2)
    }

    @Test func theTabIsReported() {
        let tasks = ClaudeUsageTasks()
        tasks.tab = .history
        #expect(tasks.snapshot(popover: nil).tab == .history)
    }
}

struct UsageTokenTextTests {
    private let locale = Locale(identifier: "en_US")

    @Test func tokenCountsAreShort() {
        #expect(UsageText.tokens(1_234_567, locale: locale) == "1.2M")
        #expect(UsageText.tokens(950, locale: locale) == "950")
    }
}
