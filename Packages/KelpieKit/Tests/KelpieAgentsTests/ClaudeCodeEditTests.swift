import Foundation
@testable import KelpieAgents
import KelpieCore
import Testing

struct ClaudeCodeEditTests {
    private let claude = ClaudeCode()

    private func edited(_ event: String, _ extra: String) -> String? {
        let input = Data(#"{"session_id":"abc123","cwd":"/Users/x","hook_event_name":"\#(event)",\#(extra)}"#.utf8)
        return claude.report(AgentHook(arguments: ["4242"], input: input, environment: [:], agentArguments: nil))?.edited
    }

    @Test(arguments: [
        #""tool_name":"Edit","tool_input":{"file_path":"/work/deploy/values.yaml"},"tool_use_id":"t1""#,
        #""tool_name":"MultiEdit","tool_input":{"file_path":"/work/deploy/values.yaml"},"tool_use_id":"t1""#,
        #""tool_name":"Write","tool_input":{"file_path":"/work/deploy/values.yaml","content":"a"},"tool_use_id":"t1""#,
    ])
    func aFinishedEditNamesItsFile(_ extra: String) {
        #expect(edited("PostToolUse", extra) == "/work/deploy/values.yaml")
    }

    @Test func aNotebookEditNamesItsNotebook() {
        #expect(edited("PostToolUse", #""tool_name":"NotebookEdit","tool_input":{"notebook_path":"/work/a/b.ipynb"}"#) == "/work/a/b.ipynb")
    }

    /// A denied edit never runs its tool, and a failed one changed nothing, so neither links a companion.
    @Test(arguments: ["PreToolUse", "PostToolUseFailure"])
    func onlyAnEditThatWentThroughCounts(_ event: String) {
        #expect(edited(event, #""tool_name":"Edit","tool_input":{"file_path":"/work/deploy/values.yaml"}"#) == nil)
    }

    @Test func readsAndShellCommandsAreNoEdits() {
        #expect(edited("PostToolUse", #""tool_name":"Read","tool_input":{"file_path":"/work/deploy/values.yaml"}"#) == nil)
        #expect(edited("PostToolUse", #""tool_name":"Bash","tool_input":{"command":"sed -i s/a/b/ /work/x"}"#) == nil)
    }

    @Test func aRelativePathIsIgnoredAndDotsAreResolved() {
        #expect(edited("PostToolUse", #""tool_name":"Edit","tool_input":{"file_path":"deploy/values.yaml"}"#) == nil)
        #expect(edited("PostToolUse", #""tool_name":"Edit","tool_input":{"file_path":"/work/app/../deploy/x"}"#) == "/work/deploy/x")
    }

    /// A subagent's hooks carry its ID, and its edits count for the agent that started it.
    @Test func aSubagentsEditCountsToo() {
        let input = #""tool_name":"Edit","tool_input":{"file_path":"/work/deploy/x"},"agent_id":"sub1""#
        #expect(edited("PostToolUse", input) == "/work/deploy/x")
    }
}
