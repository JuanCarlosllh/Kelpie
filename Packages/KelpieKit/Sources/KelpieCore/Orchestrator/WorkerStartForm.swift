/// What the start form in the orchestrator's space holds. It sends `worker.handover` the arguments of `worker.start`.
public struct WorkerStartForm: Equatable, Sendable {
    /// The project's folder, which `worker.start` resolves.
    public var project: String
    /// A branch name, or a Jira key or link.
    public var target: String
    public var workflow: String?
    public var prompt: String
    public var model: String

    public init(project: String = "", target: String = "", workflow: String? = nil, prompt: String = "", model: String = "") {
        self.project = project
        self.target = target
        self.workflow = workflow
        self.prompt = prompt
        self.model = model
    }

    public var canStart: Bool {
        ![project, target, prompt].contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    public func arguments(orchestratorIsRunning: Bool) -> [String: String] {
        let target = target.trimmingCharacters(in: .whitespacesAndNewlines)
        var arguments = ["project": project, "prompt": prompt]
        arguments[JiraIssueInput.classify(target) == .name ? "name" : "issue"] = target
        let model = model.trimmingCharacters(in: .whitespaces)
        if !model.isEmpty { arguments["model"] = model }
        if orchestratorIsRunning, let workflow, !workflow.isEmpty { arguments["workflow"] = workflow }
        return arguments
    }
}
