import ArgumentParser
import Foundation
import KelpieControl
import KelpieCore

struct Worker: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Start and list the orchestrator's workers.",
        discussion: "In the orchestrator's terminal these reach Kelpie through the orchestrator's own socket.",
        subcommands: [Start.self, List.self],
    )

    struct Start: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Start a worker: a new worktree with Claude Code on the prompt. Prints the worker.",
            discussion: "Pass --prompt - to read the prompt from standard input, for example from a heredoc.",
        )

        @Option(help: "The project: its name, its folder or its ID.")
        var project: String

        @Option(help: "The new branch and worktree name. Give this or --issue.")
        var name: String?

        @Option(help: "A Jira issue key or link, which names the branch. Give this or --name.")
        var issue: String?

        @Option(help: "The starting prompt of Claude Code, or - to read it from standard input.")
        var prompt: String

        @Option(help: "Claude Code's model, such as opus or sonnet. Defaults to the user's.")
        var model: String?

        @Option(help: "Claude Code's permission mode: acceptEdits, auto, dontAsk, manual or plan. Defaults to the user's.")
        var mode: String?

        @OptionGroup var connection: Connection

        func run() {
            var arguments = ["project": project, "prompt": prompt == "-" ? Self.standardInput() : prompt]
            arguments["name"] = name
            arguments["issue"] = issue
            arguments["model"] = model
            arguments["mode"] = mode
            let response = connection.send(.invoke(id: CommandDescriptor.startWorker.id, arguments: arguments), defaultTimeout: 60)
            guard case let .answered(_, .worker(worker)) = response else { unexpected(response) }
            Output.print(worker)
        }

        /// A heredoc ends with a newline that is no part of the prompt.
        private static func standardInput() -> String {
            let text = String(bytes: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8) ?? ""
            return text.hasSuffix("\n") ? String(text.dropLast()) : text
        }
    }

    struct List: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "List the workers the orchestrator owns, with their terminal, worktree and agent state.")

        @OptionGroup var connection: Connection

        func run() {
            let response = connection.send(.invoke(id: CommandDescriptor.listWorkers.id, arguments: [:]))
            guard case let .answered(_, .workers(workers)) = response else { unexpected(response) }
            Output.print(workers)
        }
    }
}
