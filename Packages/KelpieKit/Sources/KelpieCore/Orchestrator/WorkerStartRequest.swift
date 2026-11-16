/// What the worker's agent starts with. The prompt is the agent's starting prompt, never typed text.
public struct WorkerAgent: Equatable, Sendable {
    public let prompt: String
    public let model: String?
    public let mode: String?

    public init(prompt: String, model: String?, mode: String?) {
        self.prompt = prompt
        self.model = model
        self.mode = mode
    }
}

public struct WorkerStartRequest: Equatable, Sendable {
    public static let skipsPermissions = "Kelpie never starts a worker that skips permissions"
    /// Claude Code's permission modes without bypassPermissions.
    public static let modes = ["acceptEdits", "auto", "dontAsk", "manual", "plan"]

    public let project: String
    public let source: WorktreeRequest.Source
    public let agent: WorkerAgent
    /// The orchestrator's skill that takes the worker through its task. Kelpie only shows its name.
    public let workflow: String?

    public init(project: String, source: WorktreeRequest.Source, agent: WorkerAgent, workflow: String? = nil) {
        self.project = project
        self.source = source
        self.agent = agent
        self.workflow = workflow
    }

    public init(arguments: [String: String]) throws(CommandError) {
        if arguments.keys.contains(where: Self.namesSkipping) || arguments["mode"] == "bypassPermissions" {
            throw .invalidArguments(Self.skipsPermissions)
        }
        var rest = arguments
        let project = rest.removeValue(forKey: "project")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let prompt = rest.removeValue(forKey: "prompt") ?? ""
        let model = rest.removeValue(forKey: "model")
        let mode = rest.removeValue(forKey: "mode")
        let workflow = rest.removeValue(forKey: "workflow")?.trimmingCharacters(in: .whitespacesAndNewlines)
        let worktree = rest.filter { $0.key == "name" || $0.key == "issue" }
        try rest.filter { worktree[$0.key] == nil }.rejectUnknown()
        guard !project.isEmpty else { throw .invalidArguments("project is required") }
        guard worktree.count == 1 else { throw .invalidArguments(worktree.isEmpty ? "name or issue is required" : "give name or issue, not both") }
        let source = try WorktreeRequest(arguments: worktree).source
        guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw .invalidArguments("prompt is required") }
        if let model, model.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9._:\[\]-]*/) == nil {
            throw .invalidArguments("model must be a model name such as opus or sonnet")
        }
        if let mode, !Self.modes.contains(mode) {
            throw .invalidArguments("mode must be one of \(Self.modes.dropLast().joined(separator: ", ")) or \(Self.modes.last ?? "")")
        }
        let agent = WorkerAgent(prompt: prompt, model: model, mode: mode)
        self.init(project: project, source: source, agent: agent, workflow: workflow?.isEmpty == false ? workflow : nil)
    }

    private static func namesSkipping(_ key: String) -> Bool {
        let lowered = key.lowercased()
        return lowered.contains("dangerously") || lowered.contains("skip-permissions") || lowered.contains("bypass")
    }
}
