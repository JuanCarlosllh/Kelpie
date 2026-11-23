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
        Conversation.entries(from: lines.map { Data($0.utf8) }).map { entry in
            switch entry.item {
            case let .user(text, _): "you: \(text)"
            case let .reply(text, _): "orchestrator: \(text)"
            case let .tools(calls): "tools: " + calls.map(\.label).joined(separator: " | ")
            case let .shell(command, output, _): "shell: \(command)" + (output.map { " → \($0)" } ?? " running")
            case let .subagent(run): "subagent \(run.kind): \(run.description) \(run.state.rawValue)" + (run.result.map { " → \($0)" } ?? "")
            case .compacted: "compacted"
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

    private func agent(_ id: String, _ description: String, type: String = "Explore") -> String {
        let input = #"{"description":"\#(description)","subagent_type":"\#(type)","prompt":"look"}"#
        let block = #"{"type":"tool_use","id":"\#(id)","name":"Agent","input":\#(input)}"#
        return #"{"type":"assistant","timestamp":"2026-11-16T10:00:02Z","message":{"id":"m-\#(id)","content":[\#(block)]}}"#
    }

    private func agentResult(_ id: String, _ text: String, status: String, error: Bool = false) -> String {
        let block = #"{"type":"tool_result","tool_use_id":"\#(id)","is_error":\#(error),"content":[{"type":"text","text":"\#(text)"}]}"#
        return #"{"type":"user","timestamp":"2026-11-16T10:01:00Z","toolUseResult":{"status":"\#(status)"},"message":{"role":"user","content":[\#(block)]}}"#
    }

    @Test func aForegroundSubagentEndsWithItsResultAndSplitsTheTools() {
        let lines = [
            user("How do workers report?"),
            tool("m1", "Bash", #"{"command":"gh pr view 412"}"#),
            agent("t1", "Find how workers report"),
            agentResult("t1", "Through hooks.", status: "completed"),
            text("m2", "Through hooks."),
        ]

        #expect(items(lines) == [
            "you: How do workers report?",
            "tools: Bash · gh pr view 412",
            "subagent Explore: Find how workers report finished → Through hooks.",
            "orchestrator: Through hooks.",
        ])
    }

    @Test func aBackgroundSubagentRunsUntilItsNoticeArrives() {
        let launched = [
            agent("t2", "Check Jira status", type: "general-purpose"),
            agentResult("t2", "Async agent launched", status: "async_launched"),
            text("m3", "I asked a subagent."),
        ]
        let notice = "<task-notification>\n<task-id>a1</task-id>\n<tool-use-id>t2</tool-use-id>\n<status>completed</status>\n"
            + "<result>ACME-12345 is in review.</result>\n</task-notification>"

        #expect(items(launched) == ["subagent general-purpose: Check Jira status running", "orchestrator: I asked a subagent."])
        #expect(items(launched + [user(notice)]) == [
            "subagent general-purpose: Check Jira status finished → ACME-12345 is in review.", "orchestrator: I asked a subagent.",
        ])
    }

    @Test func anInterruptedSubagentIsStoppedAndAnotherErrorFailed() {
        let lines = [
            agent("t3", "Read the roster"),
            agentResult("t3", "[Request interrupted by user for tool use]", status: "", error: true),
            agent("t4", "Read the logs"),
            agentResult("t4", "Agent crashed", status: "", error: true),
        ]

        #expect(items(lines) == [
            "subagent Explore: Read the roster stopped → [Request interrupted by user for tool use]",
            "subagent Explore: Read the logs failed → Agent crashed",
        ])
    }

    private func line(_ uuid: String, _ json: String) -> Data {
        Data(json.replacingOccurrences(of: #"{"type":"#, with: #"{"uuid":"\#(uuid)","type":"#).utf8)
    }

    private func ids(_ lines: [Data]) -> [String] {
        Conversation.entries(from: lines).map(\.id)
    }

    @Test func anItemKeepsItsIdWhenEarlierLinesLeaveTheWindow() {
        let lines = [
            line("u1", user("Take KEL-142 through review")),
            line("a1", text("msg_a", "On it.")),
            line("a2", tool("msg_b", "Bash", #"{"command":"gh pr view 412"}"#)),
            line("u2", user("And KEL-143?")),
            line("a3", text("msg_c", "Started.")),
        ]

        #expect(ids(lines) == ["u1", "a1/0", "a2/0", "u2", "a3/0"])
        #expect(ids(Array(lines.dropFirst(2))) == ["a2/0", "u2", "a3/0"])
    }

    @Test func twoTextBlocksOfOneLineGetTheirOwnIDsAndARepeatedUUIDFallsBackToItsPlace() {
        let both = #"{"type":"assistant","message":{"id":"msg_a","content":[{"type":"text","text":"First."},{"type":"text","text":"Second."}]}}"#

        #expect(ids([line("a1", both), line("u1", user("One")), line("u1", user("Two"))]) == ["a1/0", "a1/1", "u1", "#3"])
        #expect(ids([Data(user("One").utf8), Data(user("Two").utf8)]) == ["#0", "#1"])
    }

    @Test func aReplyCarriesItsBlocksParsedOnce() throws {
        let reply = "## Status\n\n- KEL-142 in review\n- KEL-143 started"
        let json = try #require(String(bytes: JSONEncoder().encode(reply), encoding: .utf8))
        let lines = [Data(#"{"type":"assistant","message":{"id":"msg_a","content":[{"type":"text","text":\#(json)}]}}"#.utf8)]

        #expect(Conversation.entries(from: lines).map(\.blocks) == [MarkdownBlocks.parse(reply)])
    }

    @Test func aShellCommandShowsWithItsOutputAndNoOutputYetWhileItRuns() {
        let command = user("<bash-input> gh pr close 2608</bash-input>")
        let output = user("<bash-stdout>✓ Closed pull request #2608</bash-stdout><bash-stderr>warning: slow</bash-stderr>")
        let silent = user("<bash-stdout>(Bash completed with no output)</bash-stdout><bash-stderr></bash-stderr>")

        #expect(items([command]) == ["shell: gh pr close 2608 running"])
        #expect(items([command, output, user("Thanks")]) == ["shell: gh pr close 2608 → ✓ Closed pull request #2608\nwarning: slow", "you: Thanks"])
        #expect(items([user("<bash-input>ls</bash-input>"), silent]) == ["shell: ls → (Bash completed with no output)"])
        #expect(items([output]).isEmpty)
    }

    private func reply(
        _ id: String, model: String = "claude-opus-5-5", input: Int, cached: Int = 0, output: Int, sidechain: Bool = false,
    ) -> String {
        let usage = #"{"input_tokens":\#(input),"cache_creation_input_tokens":0,"cache_read_input_tokens":\#(cached),"output_tokens":\#(output)}"#
        let message = #"{"id":"\#(id)","model":"\#(model)","content":[{"type":"text","text":"ok"}],"usage":\#(usage)}"#
        return #"{"type":"assistant","isSidechain":\#(sidechain),"message":\#(message)}"#
    }

    private func boundary(before tokens: Int, trigger: String = "manual", at timestamp: String = "2026-11-19T14:51:38Z") -> String {
        let metadata = #"{"trigger":"\#(trigger)","preTokens":\#(tokens)}"#
        let line = #"{"type":"system","subtype":"compact_boundary","uuid":"b1","timestamp":"\#(timestamp)","content":"Conversation compacted""#
        return #"\#(line),"compactMetadata":\#(metadata)}"#
    }

    private func context(_ lines: [String]) -> ContextUsage? {
        Conversation.context(from: lines.map { Data($0.utf8) })
    }

    @Test func theContextIsWhatTheLastReplySentAndAdded() {
        let usage = context([user("Hi"), reply("m1", input: 10, cached: 20000, output: 500), reply("m2", input: 4, cached: 30000, output: 900)])

        #expect(usage?.tokens == 30904)
        #expect(usage?.parts == ContextParts(cached: 30000, new: 4, output: 900))
        #expect(usage?.model == "claude-opus-5-5")
        #expect(usage?.window == ContextUsage.standardWindow)
        #expect(context([user("Hi")]) == nil)
    }

    @Test func subagentsAndSyntheticRepliesDoNotMeasureTheContext() {
        let main = reply("m1", input: 4, cached: 50000, output: 100)
        let usage = context([main, reply("s1", input: 1, cached: 900_000, output: 1, sidechain: true), reply("m2", model: "<synthetic>", input: 0, output: 0)])

        #expect(usage?.tokens == 50104)
        #expect(usage?.window == ContextUsage.standardWindow)
    }

    @Test func aCompactionForgetsTheCountUntilTheNextReplyButRemembersTheWindow() {
        let before = reply("m1", input: 4, cached: 240_000, output: 100)

        #expect(context([before, boundary(before: 249_857)])?.isCompacted == true)
        let after = context([before, boundary(before: 249_857), reply("m2", input: 4, cached: 30000, output: 100)])
        #expect(after?.tokens == 30104)
        #expect(after?.window == ContextUsage.extendedWindow)
    }

    @Test func theLastCompactionKeepsItsTimeTriggerAndSize() throws {
        let first = boundary(before: 120_000, trigger: "manual", at: "2026-11-19T10:00:00Z")
        let last = boundary(before: 180_000, trigger: "auto", at: "2026-11-19T14:51:38Z")
        let usage = context([first, reply("m1", input: 4, cached: 30000, output: 100), last, reply("m2", input: 4, cached: 20000, output: 100)])

        let compaction = try #require(usage?.lastCompaction)
        #expect(compaction.isAutomatic)
        #expect(compaction.tokensBefore == 180_000)
        #expect(try compaction.date == Date("2026-11-19T14:51:38Z", strategy: .iso8601))
        #expect(context([reply("m1", input: 4, cached: 30000, output: 100)])?.lastCompaction == nil)
    }

    @Test func aCompactionShowsAsADividerAndHidesItsSummary() {
        let summary = #"{"type":"user","isCompactSummary":true,"message":{"role":"user","content":"This session is being continued."}}"#
        let lines = [
            user("Status?"),
            text("m1", "All green."),
            boundary(before: 120_000),
            summary,
            user("<local-command-caveat>Caveat: run directly</local-command-caveat>", meta: true),
            user("<command-name>/compact</command-name><command-message>compact</command-message><command-args></command-args>"),
            user("<local-command-stdout>Compacted</local-command-stdout>"),
        ]

        #expect(items(lines) == ["you: Status?", "orchestrator: All green.", "compacted", "you: /compact"])
    }

    @Test func aDraftThatStartsWithABangRunsInTheShell() {
        #expect(Conversation.isShell("!git status"))
        #expect(!Conversation.isShell("Run !git status"))
    }
}
