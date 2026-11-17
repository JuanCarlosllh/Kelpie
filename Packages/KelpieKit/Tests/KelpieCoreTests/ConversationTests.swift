import Foundation
@testable import KelpieCore
import Testing

struct ConversationTests {
    private func user(_ text: String, meta: Bool = false) -> String {
        let content = (try? String(data: JSONEncoder().encode(text), encoding: .utf8)) ?? "\"\""
        return #"{"type":"user","isMeta":\#(meta),"timestamp":"2026-11-16T10:00:00Z","message":{"role":"user","content":\#(content)}}"#
    }

    private func text(_ id: String, _ text: String) -> String {
        #"{"type":"assistant","timestamp":"2026-11-16T10:00:01Z","message":{"id":"\#(id)","content":[{"type":"text","text":"\#(text)"}]}}"#
    }

    private func tool(_ id: String, _ name: String, _ input: String) -> String {
        let block = #"{"type":"tool_use","name":"\#(name)","input":\#(input)}"#
        return #"{"type":"assistant","timestamp":"2026-11-16T10:00:02Z","message":{"id":"\#(id)","content":[\#(block)]}}"#
    }

    private let result = #"{"type":"user","message":{"role":"user","content":[{"type":"tool_result","content":"ok"}]}}"#

    private func items(_ lines: [String]) -> [String] {
        Conversation.items(from: lines.map { Data($0.utf8) }).map { item in
            switch item {
            case let .user(text, _): "you: \(text)"
            case let .reply(text, _): "orchestrator: \(text)"
            case let .tools(calls): "tools: " + calls.map(\.label).joined(separator: " | ")
            }
        }
    }

    private func queued(_ prompt: String) -> String {
        let content = (try? String(data: JSONEncoder().encode(prompt), encoding: .utf8)) ?? "\"\""
        return #"{"type":"attachment","timestamp":"2026-11-16T10:00:03Z","attachment":{"type":"queued_command","prompt":\#(content)}}"#
    }

    @Test func aMessageQueuedDuringATurnIsTheUsersButAWakeUpIsNot() {
        let lines = [
            user("Take KEL-142 through review"),
            tool("m1", "Bash", #"{"command":"gh pr view 412"}"#),
            queued("Also check KEL-151"),
            queued("<task-notification>\n<task-id>b1</task-id>\n</task-notification>"),
            text("m2", "Both are on it."),
        ]

        #expect(items(lines) == [
            "you: Take KEL-142 through review",
            "tools: Bash · gh pr view 412",
            "you: Also check KEL-151",
            "orchestrator: Both are on it.",
        ])
    }

    @Test func toolsBetweenTwoRepliesCollapseInPlace() {
        let lines = [
            user("Take KEL-142 through review"),
            text("m1", "Starting it."),
            tool("m1", "Bash", #"{"command":"kelpie worker start --project app"}"#),
            result,
            tool("m2", "mcp__claude_ai_Atlassian__transitionJiraIssue", #"{"issue":"KEL-142"}"#),
            result,
            tool("m2", "Bash", #"{"command":"gh pr view 412 --json state"}"#),
            result,
            text("m3", "It is in review."),
        ]

        #expect(items(lines) == [
            "you: Take KEL-142 through review",
            "orchestrator: Starting it.",
            "tools: Atlassian · transitionJiraIssue | Bash · gh pr view 412 --json state",
            "orchestrator: It is in review.",
        ])
    }

    @Test func kelpieCallsAndWakeUpsStayOut() {
        let lines = [
            user("<task-notification>\n<task-id>1</task-id>\n</task-notification>"),
            tool("m1", "Bash", #"{"command":"kelpie wait","run_in_background":true}"#),
            result,
            tool("m1", "Bash", #"{"command":"  kelpie worker step 7 review"}"#),
            result,
        ]

        #expect(items(lines).isEmpty)
    }

    @Test func aReplyAfterAWakeUpStillShows() {
        let lines = [user("<task-notification>x</task-notification>"), text("m1", "BIL-88 waits for your approval.")]

        #expect(items(lines) == ["orchestrator: BIL-88 waits for your approval."])
    }

    @Test func systemLinesAreNotTheUsers() {
        let lines = [
            user("<local-command-caveat>x</local-command-caveat>"),
            user("<local-command-stdout>x</local-command-stdout>"),
            user("<system-reminder>x</system-reminder>"),
            user("Caveat", meta: true),
            #"{"type":"user","isSidechain":true,"message":{"role":"user","content":"a subagent's prompt"}}"#,
            #"{"type":"assistant","isSidechain":true,"message":{"id":"s","content":[{"type":"text","text":"a subagent's reply"}]}}"#,
            #"{"type":"summary","summary":"x"}"#,
            "not json",
        ]

        #expect(items(lines).isEmpty)
    }

    @Test func aSlashCommandTheUserTypedShowsAsTheirs() {
        let typed = "<command-message>review</command-message>\n<command-name>/review</command-name>\n<command-args>KEL-1 now</command-args>"
        #expect(items([user(typed)]) == ["you: /review KEL-1 now"])
        #expect(items([user("<command-name>/clear</command-name>\n<command-args></command-args>")]) == ["you: /clear"])
    }

    @Test func aToolLabelIsShort() {
        #expect(ToolCall(name: "Read", input: ["file_path": "/a/b/c.swift"]).label == "Read · c.swift")
        #expect(ToolCall(name: "Skill", input: ["skill": "workflows:review"]).label == "Skill · workflows:review")
        #expect(ToolCall(name: "WebFetch", input: [:]).label == "WebFetch")
        #expect(ToolCall(name: "Bash", input: ["command": String(repeating: "x", count: 200)]).label.count <= 70)
    }
}
