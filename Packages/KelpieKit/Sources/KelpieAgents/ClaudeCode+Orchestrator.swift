import KelpieCore

public extension ClaudeCode {
    static let orchestratorPluginFolder = "kelpie-orchestrator-plugin"
    static let orchestratorPromptFile = "system-prompt.md"
    static let workerPromptFile = "worker-prompt.md"
    /// Stands in for `claude` in the orchestrator, so `make smoke` needs no Claude login.
    static let orchestratorProgramKey = "KELPIE_ORCHESTRATOR_CLAUDE"
    /// The system prompt also forbids editing through the shell, which no tool list can stop.
    static let editingTools = ["Edit", "MultiEdit", "Write", "NotebookEdit"]
    /// Command-line settings outrank the user's `settings.local.json`, which may turn the sandbox on.
    static let unsandboxed = #"{"sandbox":{"enabled":false}}"#

    /// Every flag is one `options(from:)` keeps, so the resume of the orchestrator loads the same plugins and prompt.
    static func orchestratorCommand(program: String, resources: String, workflows: String, skipsPermissions: Bool = false) -> String {
        let plugin = "\(resources)/\(orchestratorPluginFolder)"
        let skipping = skipsPermissions ? ["--dangerously-skip-permissions", "--settings", unsandboxed] : []
        let words = [program] + skipping + [
            "--plugin-dir", plugin,
            "--plugin-dir", workflows,
            "--append-system-prompt-file", "\(plugin)/\(orchestratorPromptFile)",
            "--disallowedTools", editingTools.joined(separator: ","),
        ]
        return words.map(ShellWords.quoted).joined(separator: " ")
    }

    /// `--` ends the flags, so a prompt that starts with a dash stays the prompt, and resume drops what follows it.
    static func workerCommand(program: String, agent: WorkerAgent, resources: String? = nil, skipsPermissions: Bool = false) -> String {
        var words = [program]
        if skipsPermissions { words.append("--dangerously-skip-permissions") }
        if let resources { words += ["--append-system-prompt-file", "\(resources)/\(orchestratorPluginFolder)/\(workerPromptFile)"] }
        if let model = agent.model { words += ["--model", model] }
        if let mode = agent.mode { words += ["--permission-mode", mode] }
        return (words + ["--", agent.prompt]).map(ShellWords.quoted).joined(separator: " ")
    }
}
