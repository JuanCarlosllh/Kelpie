import ArgumentParser
import KelpieControl
import KelpieCore

struct Agents: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "List every agent in Kelpie with its terminal, project, branch, state, since and whether it is a worker of the orchestrator.",
        discussion: "It never shows what an agent was asked or asks. Only the workers can be steered.",
    )

    @OptionGroup var connection: Connection

    func run() {
        let response = connection.send(.invoke(id: CommandDescriptor.listAgents.id, arguments: [:]))
        guard case let .answered(_, .agents(agents)) = response else { unexpected(response) }
        Output.print(agents)
    }
}
