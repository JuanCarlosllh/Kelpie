import Foundation
@testable import KelpieAgents
import KelpieCore
import Testing

/// Hook data as Claude Code 2.1.322 sent it in the spike, with two parallel subagents and one in the background.
struct ClaudeSubagentTests {
    private let claude = ClaudeCode()

    private func report(_ event: String, _ extra: String) -> AgentReport? {
        let input = #"{"session_id":"abc123","hook_event_name":"\#(event)",\#(extra)}"#
        return claude.report(AgentHook(arguments: ["4242"], input: Data(input.utf8), environment: [:], agentArguments: nil))
    }

    @Test func anAgentCallStartsASubagentWithItsTypeAndTask() {
        let started = report(
            "PreToolUse",
            #""tool_name":"Agent","tool_use_id":"t1","tool_input":{"description":"Find callers","subagent_type":"Explore","prompt":"p"}"#,
        )

        #expect(started?.change == .working)
        #expect(started?.subagent == .started(Subagent(id: "t1", type: "Explore", task: "Find callers")))
    }

    @Test func aForegroundCallEndsItsSubagentAndABackgroundOneNamesIt() {
        let ended = report("PostToolUse", #""tool_name":"Agent","tool_use_id":"t1","tool_response":{"status":"completed","content":[]}"#)
        let failed = report("PostToolUseFailure", #""tool_name":"Agent","tool_use_id":"t1","error":"x""#)
        let launched = report(
            "PostToolUse", #""tool_name":"Agent","tool_use_id":"t2","tool_response":{"isAsync":true,"status":"async_launched","agentId":"a9"}"#,
        )

        #expect(ended?.subagent == .finished(call: "t1"))
        #expect(failed?.subagent == .finished(call: "t1"))
        #expect(launched?.subagent == .launched(call: "t2", agent: "a9"))
        #expect(launched?.change == .working)
    }

    @Test func aSubagentStopEndsItInTheBackground() {
        let stopped = report("SubagentStop", #""agent_id":"a9","agent_type":"Explore","stop_hook_active":false"#)

        #expect(stopped?.change == .background)
        #expect(stopped?.subagent == .stopped(agent: "a9"))
    }

    @Test func aSubagentsToolsAreBackgroundWorkAndItsHandBackIsNothing() {
        let tool = report("PreToolUse", #""agent_id":"a9","tool_name":"Bash","tool_use_id":"t3","tool_input":{"command":"rg alpha"}"#)
        let handBack = report("PreToolUse", #""agent_id":"a9","tool_name":"SubagentHandback","tool_use_id":"t4","tool_input":{"message":"x"}"#)

        #expect(tool?.change == .background)
        #expect(tool?.detail == AgentDetail(tool: "Bash", target: "rg alpha", toolUse: "t3"))
        #expect(handBack == nil)
    }

    @Test(arguments: [
        "<agent-message from=\\\"a9\\\">\\n[Subagent hand-back] report",
        "<task-notification>\\n<task-id>b1</task-id>",
    ])
    func aReportThatComesBackAsAPromptRunsTheAgentButIsNoPrompt(prompt: String) {
        let back = report("UserPromptSubmit", #""prompt":"\#(prompt)""#)

        #expect(back?.change == .running)
        #expect(back?.detail == nil)
    }

    @Test func aToolResponseOfAnotherShapeEndsTheCall() {
        #expect(report("PostToolUse", #""tool_name":"Agent","tool_use_id":"t1","tool_response":"done""#)?.subagent == .finished(call: "t1"))
        #expect(report("PostToolUse", #""tool_name":"Bash","tool_use_id":"t1","tool_response":{"agentId":"a9"}"#)?.subagent == nil)
    }
}
