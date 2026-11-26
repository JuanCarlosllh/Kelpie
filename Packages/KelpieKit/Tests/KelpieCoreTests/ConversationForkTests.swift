import Foundation
@testable import KelpieCore
import Testing

/// Lines as Claude Code 2.1.331 wrote them for skills that fork, in the transcripts of two workers.
struct ConversationForkTests {
    private func user(_ text: String) -> String {
        let content = (try? String(data: JSONEncoder().encode(text), encoding: .utf8)) ?? "\"\""
        return #"{"type":"user","timestamp":"2026-11-16T10:00:00Z","message":{"role":"user","content":\#(content)}}"#
    }

    private func text(_ id: String, _ text: String) -> String {
        #"{"type":"assistant","timestamp":"2026-11-16T10:00:01Z","message":{"id":"\#(id)","content":[{"type":"text","text":"\#(text)"}]}}"#
    }

    private func tool(_ id: String, _ name: String, _ input: String) -> String {
        let block = #"{"type":"tool_use","id":"\#(id)","name":"\#(name)","input":\#(input)}"#
        return #"{"type":"assistant","timestamp":"2026-11-16T10:00:02Z","message":{"id":"m-\#(id)","content":[\#(block)]}}"#
    }

    private func items(_ lines: [String]) -> [String] {
        Conversation.entries(from: lines.map { Data($0.utf8) }).map { entry in
            switch entry.item {
            case let .user(text, _): "you: \(text)"
            case let .reply(text, _): "agent: \(text)"
            case let .tools(calls): "tools: " + calls.map(\.label).joined(separator: " | ")
            case let .subagent(run): "subagent \(run.kind): \(run.description) \(run.state.rawValue)" + (run.result.map { " → \($0)" } ?? "")
            case .shell, .compacted: "other"
            }
        }
    }

    private func skill(_ id: String, _ name: String, _ arguments: String) -> String {
        tool(id, "Skill", #"{"skill":"\#(name)","args":"\#(arguments)"}"#)
    }

    private func skillResult(_ id: String, _ outcome: String) -> String {
        let block = #"{"type":"tool_result","tool_use_id":"\#(id)","content":"launched"}"#
        return #"{"type":"user","timestamp":"2026-11-16T10:00:03Z","toolUseResult":\#(outcome),"message":{"role":"user","content":[\#(block)]}}"#
    }

    private func notice(task: String, toolUse: String? = nil, status: String, result: String) -> String {
        let call = toolUse.map { "<tool-use-id>\($0)</tool-use-id>\n" } ?? ""
        return "<task-notification>\n<task-id>\(task)</task-id>\n\(call)<status>\(status)</status>\n<result>\(result)</result>\n</task-notification>"
    }

    /// A worker's skill may run in a subagent of its own, which Claude Code records as a forked skill and not as an Agent call.
    @Test func aSkillThatForksIsASubagentAndNoTool() {
        let forked = #"{"success":true,"commandName":"kit:analyze","status":"forked","background":true,"agentId":"a5"}"#
        let launched = [
            tool("t1", "Bash", #"{"command":"gh pr view 412"}"#),
            skill("t5", "kit:analyze", "What is missing?"),
            skillResult("t5", forked),
            text("m2", "The analysis runs."),
        ]

        #expect(items(launched) == [
            "tools: Bash · gh pr view 412", "subagent skill: /kit:analyze What is missing? running", "agent: The analysis runs.",
        ])
        #expect(items(launched + [user(notice(task: "a5", toolUse: "t5", status: "completed", result: "Two secrets."))])[1]
            == "subagent skill: /kit:analyze What is missing? finished → Two secrets.")
    }

    @Test func aSkillThatRunsInTheConversationStaysATool() {
        let lines = [skill("t6", "kit:plan", "KEL-1"), skillResult("t6", #"{"success":true,"commandName":"kit:plan"}"#), text("m2", "Planned.")]

        #expect(items(lines) == ["tools: Skill · kit:plan", "agent: Planned."])
    }

    private func forkedCommand(_ agent: String, _ description: String) -> String {
        let launch = #"{\"agentId\":\"\#(agent)\",\"skillName\":\"kit:analyze\",\"description\":\"\#(description)\"}"#
        let content = #"<local-command-stdout>Running in the background</local-command-stdout>\n<forked-skill-launch>\#(launch)</forked-skill-launch>"#
        return #"{"type":"system","subtype":"local_command","timestamp":"2026-11-16T10:00:02Z","content":"\#(content)"}"#
    }

    /// The orchestrator drives a worker with slash commands, so a forked one has no tool call and only its agent names it.
    @Test func aSlashCommandThatForksIsASubagentNamedByItsAgent() {
        let launched = [user("/kit:analyze Is a < b?"), forkedCommand("a7", "/kit:analyze Is a &lt; b?\\\\nEnd with STATUS.")]

        #expect(items(launched) == ["you: /kit:analyze Is a < b?", "subagent skill: /kit:analyze Is a < b? running"])
        #expect(items(launched + [user(notice(task: "a7", status: "completed", result: "It is bound."))])[1]
            == "subagent skill: /kit:analyze Is a < b? finished → It is bound.")
        #expect(Conversation.entries(from: launched.map { Data($0.utf8) }).subagentRuns.map(\.id) == ["a7"])
    }

    /// Claude Code names the tool call only in a fork's first notice, and the user can stop or resume it afterwards.
    @Test func aLaterNoticeOfAForkNamesOnlyItsAgent() {
        let forked = #"{"success":true,"commandName":"kit:analyze","status":"forked","background":true,"agentId":"a5"}"#
        let lines = [
            skill("t5", "kit:analyze", "What is missing?"), skillResult("t5", forked),
            user(notice(task: "a5", toolUse: "t5", status: "completed", result: "Two secrets.")),
            user(notice(task: "a5", status: "killed", result: "Stopped.")),
        ]

        #expect(items(lines) == ["subagent skill: /kit:analyze What is missing? stopped → Stopped."])
        #expect(items(lines + [user(notice(task: "b1", status: "completed", result: "A shell command."))]) == items(lines))
    }
}
