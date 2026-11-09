import Foundation
import KelpieCore
import KelpieStore
import Testing

@MainActor
struct UsageHistoryFileTests {
    private let url: URL

    init() throws {
        let folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        url = folder.appendingPathComponent("Kelpie/usage-history.json")
    }

    @Test func aSavedHistoryLoadsBack() {
        var history = UsageHistory()
        history.record(ClaudeUsage(session: UsageWindow(fraction: 0.4, resetsAt: nil), week: nil), at: Date(timeIntervalSince1970: 1_794_229_200))
        UsageHistoryFile(url: url).save(history)
        #expect(UsageHistoryFile(url: url).load() == history)
    }

    @Test func aMissingOrBrokenFileStartsEmpty() throws {
        #expect(UsageHistoryFile(url: url).load().samples.isEmpty)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{".utf8).write(to: url)
        #expect(UsageHistoryFile(url: url).load().samples.isEmpty)
    }

    @Test func theEnvironmentOverridesThePath() {
        let file = UsageHistoryFile.resolve(environment: [UsageHistoryFile.environmentKey: url.path], home: "/h", variant: "debug")
        #expect(file.url == url)
        let standard = UsageHistoryFile.resolve(environment: [:], home: "/h", variant: "debug")
        #expect(standard.url.path == "/h/Library/Application Support/Kelpie/usage-history-debug.json")
    }
}
