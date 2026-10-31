import Foundation
@testable import KelpieAgents
import KelpieCore
import Testing

struct ClaudeCodeTests {
    private let claude = ClaudeCode()
    private let resources = "/Applications/Kelpie.app/Contents/Resources"

    /// Hook data as the Claude Code hooks reference shows it, with the common fields an adapter must skip.
    private func hook(_ event: String, _ extra: String = "") -> Data {
        Data("""
        {"session_id":"abc123","transcript_path":"/Users/x/.claude/projects/p/abc123.jsonl","cwd":"/Users/x",\
        "permission_mode":"default","hook_event_name":"\(event)"\(extra.isEmpty ? "" : "," + extra)}
        """.utf8)
    }

    @Test(arguments: [
        ("SessionStart", #""source":"startup""#, AgentChange.idle),
        ("SessionStart", #""source":"resume""#, .idle),
        ("SessionStart", #""source":"clear""#, .idle),
        ("UserPromptSubmit", #""prompt":"fix the bug""#, .running),
        ("PreToolUse", #""tool_name":"AskUserQuestion","tool_input":{},"tool_use_id":"t1""#, .waiting),
        ("PostToolUse", #""tool_name":"Bash","tool_input":{"command":"make"},"tool_response":{"stdout":"ok"}"#, .working),
        ("PostToolUseFailure", #""tool_name":"Bash","error":"exit 1""#, .working),
        ("Notification", #""message":"Claude needs your permission","notification_type":"permission_prompt""#, .waiting),
        ("Notification", #""message":"Claude needs your input","notification_type":"elicitation_dialog""#, .waiting),
        ("Notification", #""message":"Claude is waiting for your input","notification_type":"idle_prompt""#, .settled),
        ("Stop", #""stop_hook_active":false,"last_assistant_message":"Done.""#, .done),
        ("StopFailure", #""error":"rate_limit""#, .done),
        ("SessionEnd", #""reason":"prompt_input_exit""#, .ended),
    ])
    func eachHookMapsToItsChange(event: String, extra: String, change: AgentChange) {
        let report = claude.report(arguments: ["4242"], input: hook(event, extra))

        #expect(report == AgentReport(kind: AgentKind(rawValue: "claude"), agentSession: "abc123", processID: 4242, change: change))
    }

    /// Compaction starts a session in the middle of a turn, and the dialog events can be answered by other hooks.
    @Test(arguments: [
        ("SessionStart", #""source":"compact""#),
        ("PreToolUse", #""tool_name":"Bash","tool_input":{}"#),
        ("Notification", #""notification_type":"auth_success""#),
        ("Notification", ""),
        ("PermissionRequest", #""tool_name":"Bash""#),
        ("Elicitation", ""),
        ("SubagentStop", ""),
        ("SomethingNew", ""),
    ])
    func otherEventsGiveNoReport(event: String, extra: String) {
        #expect(claude.report(arguments: ["4242"], input: hook(event, extra)) == nil)
    }

    @Test(arguments: [[], ["claude"], ["0"], ["-3"]] as [[String]])
    func aMissingOrInvalidProcessGivesNoReport(arguments: [String]) {
        #expect(claude.report(arguments: arguments, input: hook("Stop")) == nil)
    }

    @Test(arguments: ["", "not json", #"{"hook_event_name":"Stop"}"#, #"{"session_id":"","hook_event_name":"Stop"}"#])
    func dataWithoutAnEventAndASessionGivesNoReport(input: String) {
        #expect(claude.report(arguments: ["4242"], input: Data(input.utf8)) == nil)
    }

    @Test(arguments: [
        (String?.none, "/Applications/Kelpie.app/Contents/Resources/kelpie-claude-plugin"),
        ("", "/Applications/Kelpie.app/Contents/Resources/kelpie-claude-plugin"),
        ("/u/one:/u/two", "/u/one:/u/two:/Applications/Kelpie.app/Contents/Resources/kelpie-claude-plugin"),
        ("/u/one:/Old/Kelpie.app/Contents/Resources/kelpie-claude-plugin", "/u/one:/Applications/Kelpie.app/Contents/Resources/kelpie-claude-plugin"),
    ])
    func thePluginFolderJoinsTheFoldersOfTheUser(inherited: String?, expected: String) {
        let environment = claude.environment(resources: resources, inherited: inherited.map { ["CLAUDE_CODE_PLUGIN_DIRS": $0] } ?? [:])

        #expect(environment == ["CLAUDE_CODE_PLUGIN_DIRS": expected])
    }

    @Test func theIntegrationsChangeOnlyTheirOwnVariables() {
        let environment = AgentIntegrations.environment(resources: resources, inherited: ["PATH": "/usr/bin", "CLAUDE_CODE_PLUGIN_DIRS": "/u/one"])

        #expect(environment == [
            "PATH": "/usr/bin",
            "CLAUDE_CODE_PLUGIN_DIRS": "/u/one:/Applications/Kelpie.app/Contents/Resources/kelpie-claude-plugin",
        ])
    }

    @Test func anIntegrationIsFoundByItsKind() {
        #expect(AgentIntegrations.integration(for: "claude")?.kind == AgentKind(rawValue: "claude"))
        #expect(AgentIntegrations.integration(for: "codex") == nil)
    }
}
