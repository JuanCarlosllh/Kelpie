import Foundation
import KelpieCore
@testable import KelpieUsage
import Testing

struct ClaudeSessionFilesTests {
    private let config: URL
    private let file: URL
    private let since = Date(timeIntervalSince1970: 1_794_000_000)

    init() throws {
        config = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        let folder = config.appendingPathComponent("projects/-tmp-work")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        file = folder.appendingPathComponent("session.jsonl")
    }

    private func reader() -> ClaudeSessionFiles {
        let path = config.path
        return ClaudeSessionFiles(home: "/nowhere") { ["CLAUDE_CONFIG_DIR": path] }
    }

    private func reply(_ id: String, input: Int = 10, output: Int = 5, model: String = "claude-opus-5-5", type: String = "assistant") -> String {
        let usage = #""usage":{"input_tokens":\#(input),"output_tokens":\#(output),"cache_creation_input_tokens":2,"cache_read_input_tokens":1000}"#
        let message = #"{"id":"\#(id)","model":"\#(model)","content":[{"type":"text","text":"x"}],\#(usage)}"#
        return #"{"type":"\#(type)","timestamp":"2026-11-09T12:29:20.097Z","cwd":"/tmp/work","gitBranch":"main","message":\#(message)}"# + "\n"
    }

    private func write(_ text: String) throws {
        try Data(text.utf8).write(to: file)
    }

    private func append(_ text: String) throws {
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
        try handle.close()
    }

    private func total(_ uses: [TokenUse]) -> Int {
        uses.reduce(0) { $0 + $1.tokens }
    }

    @Test func eachReplyCountsOnceWithoutCacheReads() async throws {
        try write(reply("a") + reply("a") + reply("b", model: "<synthetic>") + reply("c", type: "user") + #"{"type":"mode"}"# + "\n")
        let uses = await reader().uses(since: since)
        #expect(uses == [TokenUse(
            hour: Date(timeIntervalSince1970: 1_794_229_200 - 3600),
            folder: "/tmp/work",
            model: "claude-opus-5-5",
            tokens: 17,
            branch: "main",
        )])
    }

    @Test func aLaterReadAddsOnlyTheNewLinesAndWaitsForAnUnfinishedOne() async throws {
        let files = reader()
        try write(reply("a"))
        #expect(await total(files.uses(since: since)) == 17)
        let next = reply("b", input: 100)
        try append(reply("a") + next.prefix(40))
        #expect(await total(files.uses(since: since)) == 17)
        try append(String(next.dropFirst(40)))
        #expect(await total(files.uses(since: since)) == 17 + 107)
    }

    @Test func aRewrittenFileIsReadAgain() async throws {
        let files = reader()
        try write(reply("a", input: 1000) + reply("b"))
        _ = await files.uses(since: since)
        try write(reply("c"))
        #expect(await total(files.uses(since: since)) == 17)
    }

    @Test func filesUntouchedSinceTheStartAreSkipped() async throws {
        try write(reply("a"))
        try FileManager.default.setAttributes([.modificationDate: since.addingTimeInterval(-60)], ofItemAtPath: file.path)
        #expect(await reader().uses(since: since).isEmpty)
    }

    @Test func theConfigFolderDefaultsToTheHomeFolder() {
        #expect(ClaudeSessionFiles.folder(environment: [:], home: "/h").path == "/h/.claude/projects")
        #expect(ClaudeSessionFiles.folder(environment: ["CLAUDE_CONFIG_DIR": "/c"], home: "/h").path == "/c/projects")
    }

    /// The board shows the model of the latest reply and the tokens of the whole session, read on from the last offset.
    @Test func aSessionGivesItsLatestModelAndAllItsTokens() async throws {
        let files = reader()
        try write(reply("a") + reply("a") + reply("b", input: 100, model: "claude-sonnet-5-5"))
        #expect(await files.tokens(of: ["session", "missing"]) == ["session": SessionTokens(model: "claude-sonnet-5-5", tokens: 17 + 107)])
        try append(reply("c", model: "claude-opus-5-5"))
        #expect(await files.tokens(of: ["session"]) == ["session": SessionTokens(model: "claude-opus-5-5", tokens: 17 + 107 + 17)])
    }

    @Test func aSessionFileWithoutRepliesOrAnIDThatIsNoPlainIDGivesNothing() async throws {
        try write(reply("c", type: "user"))
        let other = config.appendingPathComponent("projects/session.jsonl")
        try Data(reply("a").utf8).write(to: other)

        #expect(await reader().tokens(of: ["session", "../session", "", "a/b"]).isEmpty)
    }

    /// The board keeps reading an old session that the activity grid no longer lists, without starting over.
    @Test func theActivityReadKeepsTheOffsetOfAWatchedSession() async throws {
        let files = reader()
        try write(reply("a", input: 10))
        _ = await files.tokens(of: ["session"])
        #expect(await files.uses(since: Date()).isEmpty)
        try write(reply("a", input: 20))
        #expect(await files.tokens(of: ["session"])["session"]?.tokens == 17)
    }
}
