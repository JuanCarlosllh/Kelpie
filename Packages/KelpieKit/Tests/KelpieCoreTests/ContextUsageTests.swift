import KelpieCore
import Testing

struct ContextUsageTests {
    @Test func theWindowIsTheStandardOneUnlessTheLaunchOrTheContextSaysMore() {
        #expect(ContextUsage(parts: ContextParts(new: 150_000), peak: 0).window == ContextUsage.standardWindow)
        #expect(ContextUsage(parts: ContextParts(new: 150_000), peak: 0, launchOptions: ["--model", "opus[1m]"]).window == ContextUsage.extendedWindow)
        #expect(ContextUsage(parts: ContextParts(new: 210_000), peak: 0).window == ContextUsage.extendedWindow)
        #expect(ContextUsage(parts: nil, peak: 249_857).window == ContextUsage.extendedWindow)
    }

    @Test func theLaunchOptionsArriveAfterTheRead() {
        let read = ContextUsage(parts: ContextParts(new: 150_000), peak: 150_000)

        #expect(read.launched(with: ["--model=sonnet[1m]"]).window == ContextUsage.extendedWindow)
        #expect(read.launched(with: ["--model=sonnet[1m]"]).tokens == 150_000)
    }

    @Test func theLaunchKeepsWhatTheReadFound() {
        let compaction = Compaction(date: nil, tokensBefore: 180_000, isAutomatic: true)
        let read = ContextUsage(parts: ContextParts(cached: 40000, new: 2000, output: 500), peak: 0, model: "claude-opus-5-5", lastCompaction: compaction)

        let launched = read.launched(with: ["--model=opus[1m]"])
        #expect(launched.parts == read.parts)
        #expect(launched.model == "claude-opus-5-5")
        #expect(launched.lastCompaction == compaction)
    }

    @Test func theFreeTokensAreWhatTheWindowHasLeft() {
        #expect(ContextUsage(parts: ContextParts(cached: 150_000, new: 4000, output: 1000), peak: 0).free == 45000)
        #expect(ContextUsage(parts: ContextParts(new: 1_200_000), peak: 0).free == 0)
        #expect(ContextUsage(parts: nil, peak: 100_000).free == nil)
    }

    @Test func theFractionStopsAtFullAndSetsTheLevel() {
        #expect(ContextUsage(parts: ContextParts(new: 100_000), peak: 0).fraction == 0.5)
        #expect(ContextUsage(parts: ContextParts(new: 100_000), peak: 0).level == .normal)
        #expect(ContextUsage(parts: ContextParts(new: 160_000), peak: 0).level == .warning)
        #expect(ContextUsage(parts: ContextParts(new: 190_000), peak: 0).level == .critical)
        #expect(ContextUsage(parts: nil, peak: 0).fraction == 0)
        #expect(ContextUsage(parts: ContextParts(new: 1_200_000), peak: 0).fraction == 1)
    }
}
