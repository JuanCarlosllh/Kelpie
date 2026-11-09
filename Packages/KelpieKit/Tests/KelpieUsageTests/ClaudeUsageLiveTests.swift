import Foundation
import KelpieCore
@testable import KelpieUsage
import Testing

private let environment = ProcessInfo.processInfo.environment
private let isLive = environment["KELPIE_LIVE_CLAUDE_USAGE"] == "1"

struct ClaudeUsageLiveTests {
    @Test("the signed-in Claude Code login reads both windows", .enabled(if: isLive))
    func readsTheRealUsage() async throws {
        let usage = try await ClaudeUsageAPI { environment }.usage()
        let session = try #require(usage.session)
        #expect((0 ... 2).contains(session.fraction))
        #expect(usage.week != nil)
        #expect(usage.plan?.title != nil)
    }
}
