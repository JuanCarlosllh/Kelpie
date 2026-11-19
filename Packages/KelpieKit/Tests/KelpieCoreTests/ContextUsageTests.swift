import KelpieCore
import Testing

struct ContextUsageTests {
    @Test func theWindowIsTheStandardOneUnlessTheLaunchOrTheContextSaysMore() {
        #expect(ContextUsage(tokens: 150_000, peak: 0).window == ContextUsage.standardWindow)
        #expect(ContextUsage(tokens: 150_000, peak: 0, launchOptions: ["--model", "opus[1m]"]).window == ContextUsage.extendedWindow)
        #expect(ContextUsage(tokens: 210_000, peak: 0).window == ContextUsage.extendedWindow)
        #expect(ContextUsage(tokens: nil, peak: 249_857).window == ContextUsage.extendedWindow)
    }

    @Test func theLaunchOptionsArriveAfterTheRead() {
        let read = ContextUsage(tokens: 150_000, peak: 150_000)

        #expect(read.launched(with: ["--model=sonnet[1m]"]).window == ContextUsage.extendedWindow)
        #expect(read.launched(with: ["--model=sonnet[1m]"]).tokens == 150_000)
    }

    @Test func theFractionStopsAtFullAndSetsTheLevel() {
        #expect(ContextUsage(tokens: 100_000, peak: 0).fraction == 0.5)
        #expect(ContextUsage(tokens: 100_000, peak: 0).level == .normal)
        #expect(ContextUsage(tokens: 160_000, peak: 0).level == .warning)
        #expect(ContextUsage(tokens: 190_000, peak: 0).level == .critical)
        #expect(ContextUsage(tokens: nil, peak: 0).fraction == 0)
        #expect(ContextUsage(tokens: 1_200_000, peak: 0).fraction == 1)
    }
}
