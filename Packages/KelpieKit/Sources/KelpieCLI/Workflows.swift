import ArgumentParser
import KelpieControl
import KelpieCore

struct Workflows: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "List the workflows in the orchestrator's workflows folder, each with its name and description.",
        discussion: "A workflow is a skill that the orchestrator loads as workflows:<name>. Kelpie reads only the description of its front matter.",
    )

    @OptionGroup var connection: Connection

    func run() {
        let response = connection.send(.invoke(id: CommandDescriptor.listWorkflows.id, arguments: [:]))
        guard case let .answered(_, .workflows(workflows)) = response else { unexpected(response) }
        Output.print(workflows)
    }
}
