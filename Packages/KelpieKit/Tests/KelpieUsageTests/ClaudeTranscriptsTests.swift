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

        guard case let .read(items, size, _) = await transcripts().conversation(of: "4f2a-session", after: nil) else {
            Issue.record("the conversation was not read")
            return
        }
        #expect(items.first?.item == .user("Fix the login bug", nil))
        #expect(items.contains { $0.item == .reply("The tests pass.", nil) })
        #expect(await transcripts().conversation(of: "4f2a-session", after: size) == .unchanged)
        #expect(await transcripts().conversation(of: "missing", after: nil) == .missing)
    }

    @Test func aReadCarriesTheContextOfTheLastReply() async throws {
        let usage = #"{"input_tokens":3,"cache_creation_input_tokens":200,"cache_read_input_tokens":40000,"output_tokens":50}"#
        let reply = #"{"type":"assistant","message":{"id":"msg_c","model":"claude-opus-5-5","content":[{"type":"text","text":"Done."}],"usage":\#(usage)}}"#
        try write(turn + [reply])

        guard case let .read(_, _, context) = await transcripts().conversation(of: "4f2a-session", after: nil) else {
            Issue.record("the conversation was not read")
            return
        }
        #expect(context?.tokens == 40253)
    }

    /// A subagent writes only its own file, so its step must reach the conversation while the session's file stays the same.
    @Test func aRunningSubagentShowsTheToolItRunsNow() async throws {
        let launch = assistant("msg_c", #"{"type":"tool_use","id":"t9","name":"Agent","input":{"description":"Find the roster","subagent_type":"Explore"}}"#)
        let result = #"[{"type":"tool_result","tool_use_id":"t9","content":"launched"}]"#
        let launched = #"{"type":"user","toolUseResult":{"status":"async_launched"},"message":{"role":"user","content":\#(result)}}"#
        try write(turn + [launch, launched])
        let subagents = file.deletingPathExtension().appendingPathComponent("subagents")
        try FileManager.default.createDirectory(at: subagents, withIntermediateDirectories: true)
        try Data(#"{"toolUseId":"t9","finished":false}"#.utf8).write(to: subagents.appendingPathComponent("agent-a9.meta.json"))
        let step = assistant("msg_s", #"{"type":"tool_use","id":"s1","name":"Read","input":{"file_path":"/work/WorkerFile.swift"}}"#)
        try Data((step + "\n").utf8).write(to: subagents.appendingPathComponent("agent-a9.jsonl"))

        guard case let .read(items, size, _) = await transcripts().conversation(of: "4f2a-session", after: nil) else {
            Issue.record("the conversation was not read")
            return
        }
        #expect(items.subagentRuns.map(\.step) == ["Read · WorkerFile.swift"])

        let next = assistant("msg_t", #"{"type":"tool_use","id":"s2","name":"Grep","input":{"pattern":"roster"}}"#)
        try Data((step + "\n" + next + "\n").utf8).write(to: subagents.appendingPathComponent("agent-a9.jsonl"))
        guard case let .read(again, _, _) = await transcripts().conversation(of: "4f2a-session", after: size) else {
            Issue.record("a new step did not read the conversation again")
            return
        }
        #expect(again.subagentRuns.map(\.step) == ["Grep · roster"])
    }

    /// A forked skill's meta file names no tool call, so only the agent in the file's name ties it to its row.
    @Test func aRunningForkShowsItsStepAndEndsWithItsMeta() async throws {
        let launch = assistant("msg_c", #"{"type":"tool_use","id":"t9","name":"Skill","input":{"skill":"kit:analyze","args":"KEL-1"}}"#)
        let result = #"[{"type":"tool_result","tool_use_id":"t9","content":"launched"}]"#
        let outcome = #"{"success":true,"commandName":"kit:analyze","status":"forked","background":true,"agentId":"a5"}"#
        try write(turn + [launch, #"{"type":"user","toolUseResult":\#(outcome),"message":{"role":"user","content":\#(result)}}"#])
        let subagents = file.deletingPathExtension().appendingPathComponent("subagents")
        try FileManager.default.createDirectory(at: subagents, withIntermediateDirectories: true)
        let meta = subagents.appendingPathComponent("agent-a5.meta.json")
        try Data(#"{"agentType":"general-purpose","description":"/kit:analyze KEL-1"}"#.utf8).write(to: meta)
        let step = assistant("msg_s", #"{"type":"tool_use","id":"s1","name":"Read","input":{"file_path":"/work/WorkerFile.swift"}}"#)
        try Data((step + "\n").utf8).write(to: subagents.appendingPathComponent("agent-a5.jsonl"))

        guard case let .read(items, size, _) = await transcripts().conversation(of: "4f2a-session", after: nil) else {
            Issue.record("the conversation was not read")
            return
        }
        #expect(items.subagentRuns.map(\.step) == ["Read · WorkerFile.swift"])
        #expect(items.subagentRuns.map(\.state) == [.running])

        try Data(#"{"agentType":"general-purpose","description":"/kit:analyze KEL-1","finished":true}"#.utf8).write(to: meta)
        guard case let .read(ended, _, _) = await transcripts().conversation(of: "4f2a-session", after: size) else {
            Issue.record("the end of the fork did not read the conversation again")
            return
        }
        #expect(ended.subagentRuns.map(\.state) == [.finished])
    }
}
