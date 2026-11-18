import Foundation
import KelpieCore
@testable import KelpieUsage
import Testing

struct ClaudeTranscriptsTests {
    private let config: URL
    private let file: URL

    init() throws {
        config = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        let folder = config.appendingPathComponent("projects/-tmp-work")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        file = folder.appendingPathComponent("4f2a-session.jsonl")
    }

    private func transcripts() -> ClaudeTranscripts {
        let path = config.path
        return ClaudeTranscripts(home: "/nowhere") { ["CLAUDE_CONFIG_DIR": path] }
    }

    private func assistant(_ id: String, _ block: String, sidechain: Bool = false) -> String {
        #"{"type":"assistant","isSidechain":\#(sidechain),"message":{"id":"\#(id)","role":"assistant","content":[\#(block)]}}"#
    }

    private func text(_ value: String) -> String {
        #"{"type":"text","text":"\#(value)"}"#
    }

    private var turn: [String] {
        [
            #"{"type":"user","message":{"role":"user","content":"Fix the login bug"}}"#,
            assistant("msg_a", #"{"type":"thinking","thinking":"hmm"}"#),
            assistant("msg_a", text("Let me look at the form.")),
            assistant("msg_a", #"{"type":"tool_use","id":"t1","name":"Read","input":{}}"#),
            #"{"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t1","content":"assistant"}]}}"#,
            assistant("msg_b", text("Fixed it.")),
            assistant("msg_b", text("The tests pass.")),
            assistant("msg_side", text("subagent says hi"), sidechain: true),
            #"{"type":"system","subtype":"stop_hook_summary","content":"assistant"}"#,
            #"{"type":"system","subtype":"turn_duration","durationMs":5}"#,
        ]
    }

    private func write(_ lines: [String]) throws {
        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: file)
    }

    @Test func theLastMessageJoinsTheTextOfTheFinalReplyAndSkipsSubagents() async throws {
        try write(turn)

        #expect(await transcripts().lastMessage(of: "4f2a-session") == "Fixed it.\n\nThe tests pass.")
    }

    @Test func aReplyFarFromTheEndIsFoundByReadingFurtherBack() throws {
        try write(turn + Array(repeating: #"{"type":"system","subtype":"turn_duration","durationMs":5}"#, count: 400))

        #expect(ClaudeTranscripts.lastMessage(inFile: file.path, window: 1024) == "Fixed it.\n\nThe tests pass.")
    }

    @Test func aTranscriptWithoutRepliesAMissingSessionOrAPathInTheIDGiveNothing() async throws {
        try write([#"{"type":"user","message":{"role":"user","content":"hello"}}"#])

        #expect(await transcripts().lastMessage(of: "4f2a-session") == nil)
        #expect(await transcripts().lastMessage(of: "missing") == nil)
        #expect(await transcripts().lastMessage(of: "../4f2a-session") == nil)
    }

    @Test func theConversationIsReadOnceUntilTheFileGrows() async throws {
        try (turn.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)

        guard case let .read(items, size) = await transcripts().conversation(of: "4f2a-session", after: nil) else {
            Issue.record("the conversation was not read")
            return
        }
        #expect(items.first == .user("Fix the login bug", nil))
        #expect(items.contains(.reply("The tests pass.", nil)))
        #expect(await transcripts().conversation(of: "4f2a-session", after: size) == .unchanged)
        #expect(await transcripts().conversation(of: "missing", after: nil) == .missing)
    }
}
