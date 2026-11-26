import Foundation
@testable import KelpieAgents
import KelpieCore
import Testing

/// The bundled hooks and the adapter must agree, or a state never arrives or a hook runs for nothing.
struct ClaudePluginTests {
    private static let plugin = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Agents/\(ClaudeCode.pluginFolder)")

    private static let command = #"k="${KELPIE_SESSION_TOOL:-}"; [ -x "$k" ] || exit 0; exec "$k" report claude "$PPID""#

    private static let events = [
        "PreToolUse", "PostToolUse", "PostToolUseFailure", "PostToolBatch", "Notification", "UserPromptSubmit", "UserPromptExpansion",
        "SessionStart", "SessionEnd", "Stop", "StopFailure", "SubagentStart", "SubagentStop", "PreCompact", "PostCompact",
        "PermissionRequest", "PermissionDenied", "Elicitation", "ElicitationResult", "TeammateIdle", "CwdChanged",
    ]

    private static let matcherValues = [
        "tool": ["AskUserQuestion", "Bash", "Edit"],
        "notification": ["permission_prompt", "idle_prompt", "auth_success", "elicitation_dialog", "agent_needs_input"],
        "source": ["startup", "resume", "clear", "compact", "fork"],
    ]

    private struct Entry: Decodable {
        let matcher: String?
        let hooks: [Command]
    }

    private struct Command: Decodable {
        let type: String
        let command: String
        let timeout: Int
    }

    private struct Hooks: Decodable {
        let hooks: [String: [Entry]]
    }

    private func registered() throws -> [String: [Entry]] {
        let data = try Data(contentsOf: Self.plugin.appendingPathComponent("hooks/hooks.json"))
        return try JSONDecoder().decode(Hooks.self, from: data).hooks
    }

    private func change(_ event: String, _ value: String?) -> AgentChange? {
        let hook = switch event {
        case "PreToolUse", "PostToolUse", "PostToolUseFailure", "PermissionRequest":
            ClaudeCode.Hook(hookEventName: event, sessionId: "s", notificationType: nil, toolName: value, source: nil)
        case "Notification": ClaudeCode.Hook(hookEventName: event, sessionId: "s", notificationType: value, toolName: nil, source: nil)
        case "SessionStart": ClaudeCode.Hook(hookEventName: event, sessionId: "s", notificationType: nil, toolName: nil, source: value)
        case "SubagentStart", "SubagentStop": ClaudeCode.Hook(hookEventName: event, sessionId: "s", agentId: "a1")
        default: ClaudeCode.Hook(hookEventName: event, sessionId: "s", notificationType: nil, toolName: nil, source: nil)
        }
        return ClaudeCode.change(of: hook)
    }

    private func candidates(of event: String) -> [String?] {
        let key = switch event {
        case "PreToolUse", "PostToolUse", "PostToolUseFailure", "PermissionRequest": "tool"
        case "Notification": "notification"
        case "SessionStart": "source"
        default: ""
        }
        return Self.matcherValues[key].map { $0.map(Optional.some) } ?? [nil]
    }

    @Test func everyRegisteredHookMapsToAChange() throws {
        for (event, entries) in try registered() {
            for entry in entries {
                for value in entry.matcher.map({ $0.split(separator: "|").map { Optional(String($0)) } }) ?? candidates(of: event) {
                    #expect(change(event, value) != nil, "\(event) \(value ?? "with no matcher") runs a hook that reports nothing")
                }
            }
        }
    }

    @Test func everyMappedEventHasAHook() throws {
        let hooks = try registered()
        for event in Self.events {
            for value in candidates(of: event) where change(event, value) != nil {
                let matchers = hooks[event]?.map(\.matcher) ?? []
                let covered = matchers.contains { matcher in
                    matcher.map { $0.split(separator: "|").map(String.init).contains(value ?? "") } ?? true
                }
                #expect(covered, "\(event) \(value ?? "") maps to a change but has no hook")
            }
        }
    }

    @Test func everyHookRunsTheReportModeQuicklyAndQuietly() throws {
        let commands = try registered().values.flatMap { $0.flatMap(\.hooks) }

        #expect(!commands.isEmpty)
        for command in commands {
            #expect(command.type == "command")
            #expect(command.command == Self.command)
            #expect(command.timeout == 5)
        }
    }

    /// The board shows the tool an agent runs now, so every tool reports when it starts.
    @Test func everyToolReportsItsStart() throws {
        let entries = try #require(try registered()["PreToolUse"])

        #expect(entries.map(\.matcher) == [nil])
    }

    @Test func dialogEventsThatOtherHooksCanAnswerAreNotRegistered() throws {
        let hooks = try registered()

        #expect(hooks["PermissionRequest"] == nil)
        #expect(hooks["Elicitation"] == nil)
    }

    @Test func thePluginHasAManifest() throws {
        let data = try Data(contentsOf: Self.plugin.appendingPathComponent(".claude-plugin/plugin.json"))
        let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        #expect(manifest?["name"] as? String == "kelpie")
    }
}
