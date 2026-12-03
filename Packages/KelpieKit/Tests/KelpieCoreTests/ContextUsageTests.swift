import Foundation
import KelpieCore
import Testing

struct ContextUsageTests {
    @Test(arguments: ["claude-opus-5-5", "claude-sonnet-4-6", "claude-haiku-5-5", "claude-fable-5-2", "claude-opus-6"])
    func aCurrentModelHoldsAMillionTokensFromItsFirstReply(model: String) {
        #expect(ContextUsage(parts: ContextParts(new: 150_000), peak: 0, model: model).window == ContextUsage.extendedWindow)
    }

    @Test(arguments: [
        "claude-haiku-4-5-20251001",
        "claude-sonnet-4-5-20250929",
        "claude-opus-4-5-20251101",
        "claude-sonnet-4-20250514",
        "claude-3-7-sonnet-20250219"
    ])
    func anOlderModelHoldsTheStandardWindowUntilTheLaunchOrTheContextSaysMore(model: String) {
        #expect(ContextUsage(parts: ContextParts(new: 150_000), peak: 0, model: model).window == ContextUsage.standardWindow)
        #expect(ContextUsage(parts: ContextParts(new: 150_000), peak: 0, model: model, launchOptions: ["--model", "sonnet[1m]"]).window == ContextUsage
            .extendedWindow)
        #expect(ContextUsage(parts: ContextParts(new: 210_000), peak: 0, model: model).window == ContextUsage.extendedWindow)
    }

    @Test func withoutAReplyTheWindowIsTheStandardOneUnlessTheLaunchOrTheContextSaysMore() {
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

struct ContextReadTests {
    private func context(_ lines: [String]) -> ContextUsage? {
        Conversation.context(from: lines.map { Data($0.utf8) })
    }

    @Test func theContextIsWhatTheLastReplySentAndAdded() {
        let usage = context([ContextLines.reply("m1", input: 10, cached: 20000, output: 500), ContextLines.reply("m2", input: 4, cached: 30000, output: 900)])

        #expect(usage?.tokens == 30904)
        #expect(usage?.parts == ContextParts(cached: 30000, new: 4, output: 900))
        #expect(usage?.model == "claude-opus-5-5")
        #expect(usage?.window == ContextUsage.extendedWindow)
        #expect(context([#"{"type":"user","message":{"role":"user","content":"Hi"}}"#]) == nil)
    }

    @Test func subagentsAndSyntheticRepliesDoNotMeasureTheContext() {
        let main = ContextLines.reply("m1", model: "claude-sonnet-4-5-20250929", input: 4, cached: 50000, output: 100)
        let usage = context([
            main,
            ContextLines.reply("s1", model: "claude-sonnet-4-5-20250929", input: 1, cached: 900_000, output: 1, sidechain: true),
            ContextLines.reply("m2", model: "<synthetic>", input: 0, output: 0),
        ])

        #expect(usage?.tokens == 50104)
        #expect(usage?.window == ContextUsage.standardWindow)
    }

    @Test func aCompactionForgetsTheCountUntilTheNextReplyButRemembersTheWindow() {
        let before = ContextLines.reply("m1", model: "claude-sonnet-4-5-20250929", input: 4, cached: 240_000, output: 100)

        #expect(context([before, ContextLines.boundary(before: 249_857)])?.isCompacted == true)
        let after = context([
            before, ContextLines.boundary(before: 249_857), ContextLines.reply("m2", model: "claude-sonnet-4-5-20250929", input: 4, cached: 30000, output: 100),
        ])
        #expect(after?.tokens == 30104)
        #expect(after?.window == ContextUsage.extendedWindow)
    }

    @Test func theHistoryHasOneSampleAReplyAndANewRunAfterACompaction() {
        let first = ContextLines.reply("m1", input: 4, cached: 30000, output: 100)
        let usage = context([
            first,
            first,
            ContextLines.reply("m2", input: 4, cached: 40000, output: 100),
            ContextLines.boundary(before: 40104),
            ContextLines.reply("m3", input: 4, cached: 9000, output: 1),
        ])

        #expect(usage?.history == [
            ContextSample(tokens: 30104, run: 0), ContextSample(tokens: 40104, run: 0), ContextSample(tokens: 9005, run: 1),
        ])
    }

    @Test func theHistoryKeepsOnlyTheLatestReplies() {
        let replies = (0 ..< ContextUsage.historyLimit + 10).map { ContextLines.reply("m\($0)", input: $0, output: 0) }

        let history = context(replies)?.history
        #expect(history?.count == ContextUsage.historyLimit)
        #expect(history?.last == ContextSample(tokens: ContextUsage.historyLimit + 9, run: 0))
    }

    @Test func theLastCompactionKeepsItsTimeTriggerAndSize() throws {
        let first = ContextLines.boundary(before: 120_000, trigger: "manual", at: "2026-11-19T10:00:00Z")
        let last = ContextLines.boundary(before: 180_000, trigger: "auto", at: "2026-11-19T14:51:38Z")
        let usage = context([
            first,
            ContextLines.reply("m1", input: 4, cached: 30000, output: 100),
            last,
            ContextLines.reply("m2", input: 4, cached: 20000, output: 100),
        ])

        let compaction = try #require(usage?.lastCompaction)
        #expect(compaction.isAutomatic)
        #expect(compaction.tokensBefore == 180_000)
        #expect(try compaction.date == Date("2026-11-19T14:51:38Z", strategy: .iso8601))
        #expect(context([ContextLines.reply("m1", input: 4, cached: 30000, output: 100)])?.lastCompaction == nil)
    }
}

enum ContextLines {
    static func reply(
        _ id: String, model: String = "claude-opus-5-5", input: Int, cached: Int = 0, output: Int, sidechain: Bool = false,
    ) -> String {
        let usage = #"{"input_tokens":\#(input),"cache_creation_input_tokens":0,"cache_read_input_tokens":\#(cached),"output_tokens":\#(output)}"#
        let message = #"{"id":"\#(id)","model":"\#(model)","content":[{"type":"text","text":"ok"}],"usage":\#(usage)}"#
        return #"{"type":"assistant","isSidechain":\#(sidechain),"message":\#(message)}"#
    }

    static func boundary(before tokens: Int, trigger: String = "manual", at timestamp: String = "2026-11-19T14:51:38Z") -> String {
        let metadata = #"{"trigger":"\#(trigger)","preTokens":\#(tokens)}"#
        let line = #"{"type":"system","subtype":"compact_boundary","uuid":"b1","timestamp":"\#(timestamp)","content":"Conversation compacted""#
        return #"\#(line),"compactMetadata":\#(metadata)}"#
    }
}
