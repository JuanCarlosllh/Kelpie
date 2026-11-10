import KelpieCore

public extension ClaudeCode {
    static let orchestratorPluginFolder = "kelpie-orchestrator-plugin"
    static let orchestratorPromptFile = "system-prompt.md"
    /// Stands in for `claude` in the orchestrator, so `make smoke` needs no Claude login.
    static let orchestratorProgramKey = "KELPIE_ORCHESTRATOR_CLAUDE"
    /// The system prompt also forbids editing through the shell, which no tool list can stop.
    static let editingTools = ["Edit", "MultiEdit", "Write", "NotebookEdit"]

    /// Every flag is one `options(from:)` keeps, so the resume of the orchestrator loads the same plugin and prompt.
    static func orchestratorCommand(program: String, resources: String) -> String {
        let plugin = "\(resources)/\(orchestratorPluginFolder)"
        let words = [
            program,
            "--plugin-dir", plugin,
            "--append-system-prompt-file", "\(plugin)/\(orchestratorPromptFile)",
            "--disallowedTools", editingTools.joined(separator: ","),
        ]
        return words.map(ShellWords.quoted).joined(separator: " ")
    }
}
