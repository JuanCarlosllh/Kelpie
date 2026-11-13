import ArgumentParser
import Foundation
import KelpieControl
import KelpieCore

struct Worker: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Start, list, read and steer the orchestrator's workers.",
        discussion: "In the orchestrator's terminal these reach Kelpie through the orchestrator's own socket. A worker is named by its terminal ID.",
        subcommands: [
            Start.self,
            List.self,
            Show.self,
            Send.self,
            Interrupt.self,
            Stop.self,
            Remove.self,
            Step.self,
            Approve.self,
            Questions.self,
            Answer.self,
        ],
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

        @Option(help: "The workflow that takes the worker through its task, which the dashboard shows.")
        var workflow: String?

        @OptionGroup var connection: Connection

        func run() {
            var arguments = ["project": project, "prompt": prompt == "-" ? Worker.standardInput() : prompt]
            arguments["name"] = name
            arguments["issue"] = issue
            arguments["model"] = model
            arguments["mode"] = mode
            arguments["workflow"] = workflow
            let response = connection.send(.invoke(id: CommandDescriptor.startWorker.id, arguments: arguments), defaultTimeout: 60)
            guard case let .answered(_, .worker(worker)) = response else { unexpected(response) }
            Output.print(worker)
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

    struct Show: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Print a worker's agent state, seconds in that state, and the last message of its most recent finished turn.",
        )

        @Argument(help: "The worker's terminal ID, from kelpie worker list.")
        var terminal: Int

        @OptionGroup var connection: Connection

        func run() {
            let response = connection.send(.invoke(id: CommandDescriptor.showWorker.id, arguments: ["terminal": String(terminal)]))
            guard case let .answered(_, .workerDetails(details)) = response else { unexpected(response) }
            Output.print(details)
        }
    }

    struct Send: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Type text into an idle or done worker and submit it. A running or waiting worker fails with its state.",
            discussion: "Pass --text - to read the text from standard input, for example from a heredoc.",
        )

        @Argument(help: "The worker's terminal ID, from kelpie worker list.")
        var terminal: Int

        @Option(help: "The text to send, or - to read it from standard input.")
        var text: String

        @OptionGroup var connection: Connection

        func run() {
            let arguments = ["terminal": String(terminal), "text": text == "-" ? Worker.standardInput() : text]
            Worker.invoke(CommandDescriptor.sendToWorker, arguments, connection: connection)
        }
    }

    struct Interrupt: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Stop a worker's current turn, as Escape does, and leave its agent idle.")

        @Argument(help: "The worker's terminal ID, from kelpie worker list.")
        var terminal: Int

        @OptionGroup var connection: Connection

        func run() {
            Worker.invoke(CommandDescriptor.interruptWorker, ["terminal": String(terminal)], connection: connection)
        }
    }

    struct Stop: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "End a worker's agent and drop it from the list. Its terminal and worktree stay.",
        )

        @Argument(help: "The worker's terminal ID, from kelpie worker list.")
        var terminal: Int

        @OptionGroup var connection: Connection

        func run() {
            Worker.invoke(CommandDescriptor.stopWorker, ["terminal": String(terminal)], connection: connection, timeout: 10)
        }
    }

    struct Remove: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "End a worker's agent, then delete its worktree and branches once all of its work is merged into main.",
            discussion: "Kelpie fetches origin's main first. Uncommitted changes, an unmerged branch or a busy terminal fail it, and nothing changes.",
        )

        @Argument(help: "The worker's terminal ID, from kelpie worker list.")
        var terminal: Int

        @OptionGroup var connection: Connection

        func run() {
            Worker.invoke(CommandDescriptor.removeWorker, ["terminal": String(terminal)], connection: connection, timeout: 90)
        }
    }

    struct Step: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Record the step of its workflow that a worker is in, such as plan or review. The dashboard and show report it.",
        )

        @Argument(help: "The worker's terminal ID, from kelpie worker list.")
        var terminal: Int

        @Argument(help: "The step name, free text.")
        var name: String

        @OptionGroup var connection: Connection

        func run() {
            Worker.invoke(CommandDescriptor.stepWorker, ["terminal": String(terminal), "name": name], connection: connection)
        }
    }

    struct Approve: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Ask the user to approve before a worker moves on. kelpie wait wakes with an approval line when they decide.",
            discussion: "Pass --summary - to read the summary from standard input. Only the user can grant or refuse.",
        )

        @Argument(help: "The worker's terminal ID, from kelpie worker list.")
        var terminal: Int

        @Option(help: "What the user approves, or - to read it from standard input.")
        var summary: String

        @OptionGroup var connection: Connection

        func run() {
            let arguments = ["terminal": String(terminal), "summary": summary == "-" ? Worker.standardInput() : summary]
            Worker.invoke(CommandDescriptor.approveWorker, arguments, connection: connection)
        }
    }

    struct Questions: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "List the questions your workers wait on that you may answer, with their options and wait.",
            discussion: "Permission prompts and prompts that only the terminal can answer are the user's, so they are not listed.",
        )

        @OptionGroup var connection: Connection

        func run() {
            let response = connection.send(.invoke(id: CommandDescriptor.workerQuestions.id, arguments: [:]))
            guard case let .answered(_, .workerQuestions(questions)) = response else { unexpected(response) }
            Output.print(questions)
        }
    }

    struct Answer: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Pick an option of the question a worker waits on, as the user's Control Panel does.",
            discussion: "It fails for a permission prompt, and when the user already answered or the worker now waits on another question.",
        )

        @Argument(help: "The worker's terminal ID, from kelpie worker questions.")
        var terminal: Int

        @Argument(help: "The option's number, from 1, in the order kelpie worker questions lists them.")
        var option: Int

        @Option(help: "The question's wait from kelpie worker questions, so an answer meant for an earlier question fails.")
        var wait: Int64?

        @OptionGroup var connection: Connection

        func run() {
            var arguments = ["terminal": String(terminal), "option": String(option)]
            arguments["wait"] = wait.map(String.init)
            Worker.invoke(CommandDescriptor.answerWorker, arguments, connection: connection)
        }
    }

    private static func invoke(_ command: CommandDescriptor, _ arguments: [String: String], connection: Connection, timeout: Double = 5) {
        let response = connection.send(.invoke(id: command.id, arguments: arguments), defaultTimeout: timeout)
        guard case let .invoked(id) = response else { unexpected(response) }
        Output.print(["invoked": id.rawValue])
    }

    /// A heredoc ends with a newline that is no part of the text.
    static func standardInput() -> String {
        let text = String(bytes: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return text.hasSuffix("\n") ? String(text.dropLast()) : text
    }
}
