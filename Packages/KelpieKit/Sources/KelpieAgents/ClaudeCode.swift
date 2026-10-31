import Foundation
import KelpieCore

/// Claude Code loads the bundled plugin from `CLAUDE_CODE_PLUGIN_DIRS`, and its hooks call the report mode.
public struct ClaudeCode: AgentIntegration {
    public static let pluginFolder = "kelpie-claude-plugin"
    static let variable = "CLAUDE_CODE_PLUGIN_DIRS"

    public let kind = AgentKind(rawValue: "claude")

    public init() {}

    /// An earlier Kelpie entry is dropped, so a Kelpie inside a Kelpie terminal does not report twice.
    public func environment(resources: String, inherited: [String: String]) -> [String: String] {
        let kept = (inherited[Self.variable] ?? "").split(separator: ":").map(String.init).filter { !$0.hasSuffix("/" + Self.pluginFolder) }
        return [Self.variable: (kept + ["\(resources)/\(Self.pluginFolder)"]).joined(separator: ":")]
    }

    public func report(arguments: [String], input: Data) -> AgentReport? {
        guard let process = arguments.first.flatMap(Int32.init), process > 0 else { return nil }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let hook = try? decoder.decode(Hook.self, from: input), !hook.sessionId.isEmpty, let change = Self.change(of: hook) else { return nil }
        return AgentReport(kind: kind, agentSession: hook.sessionId, processID: process, change: change)
    }

    struct Hook: Decodable {
        let hookEventName: String
        let sessionId: String
        let notificationType: String?
        let toolName: String?
        let source: String?
    }

    static func change(of hook: Hook) -> AgentChange? {
        switch hook.hookEventName {
        case "SessionStart": hook.source == "compact" ? nil : .idle
        case "UserPromptSubmit": .running
        case "PreToolUse": hook.toolName == "AskUserQuestion" ? .waiting : nil
        case "PostToolUse", "PostToolUseFailure": .working
        case "Notification": ["permission_prompt": .waiting, "elicitation_dialog": .waiting, "idle_prompt": .settled][hook.notificationType ?? ""]
        case "Stop", "StopFailure": .done
        case "SessionEnd": .ended
        default: nil
        }
    }
}
