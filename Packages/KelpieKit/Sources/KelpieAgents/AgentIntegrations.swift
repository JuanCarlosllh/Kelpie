import KelpieCore

public enum AgentIntegrations {
    public static let all: [any AgentIntegration] = [ClaudeCode()]

    public static func integration(for kind: String) -> (any AgentIntegration)? {
        all.first { $0.kind.rawValue == kind }
    }

    /// The environment of a terminal with every integration installed.
    public static func environment(resources: String, inherited: [String: String]) -> [String: String] {
        all.reduce(inherited) { environment, agent in
            environment.merging(agent.environment(resources: resources, inherited: environment)) { $1 }
        }
    }
}
