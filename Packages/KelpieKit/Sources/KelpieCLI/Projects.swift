import ArgumentParser
import KelpieControl
import KelpieCore

struct Projects: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "List Kelpie's projects, or ask the user to clone a repository as a new project.",
        subcommands: [List.self, RequestClone.self],
        defaultSubcommand: List.self,
    )

    struct List: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "List every project with its name, folder and the URL of its origin remote.",
            discussion: "A worker starts in a project by its name, so match an issue to the project whose remote holds its code.",
        )

        @OptionGroup var connection: Connection

        func run() {
            let response = connection.send(.invoke(id: CommandDescriptor.listProjects.id, arguments: [:]), defaultTimeout: 30)
            guard case let .answered(_, .projects(projects)) = response else { unexpected(response) }
            Output.print(projects)
        }
    }

    struct RequestClone: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "request-clone",
            abstract: "Ask the user to clone a repository into their projects folder. kelpie wait wakes with a clone line when they decide.",
            discussion: "Only the user clones. A granted clone is a new project, named in the event, that workers can start in.",
        )

        @Option(help: "The repository's https, ssh or file URL, such as git@github.com:acme/app.git.")
        var url: String

        @Option(help: "Why it is needed, such as the issue whose code lives there.")
        var reason: String

        @OptionGroup var connection: Connection

        func run() {
            let response = connection.send(.invoke(id: CommandDescriptor.requestClone.id, arguments: ["url": url, "reason": reason]), defaultTimeout: 5)
            guard case let .invoked(id) = response else { unexpected(response) }
            Output.print(["invoked": id.rawValue])
        }
    }
}
