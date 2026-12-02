import ArgumentParser

@main
struct Kelpie: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "kelpie",
        abstract: "Inspect and drive a running Kelpie app over its control socket.",
        discussion: """
        Results print as one JSON line on stdout. Errors print as JSON on stderr.
        Exit codes: 1 app failure, 2 unreachable, 3 timeout, 4 protocol, 5 local I/O, 64 usage.
        """,
        subcommands: [
            Ping.self,
            State.self,
            Commands.self,
            Invoke.self,
            Screenshot.self,
            Text.self,
            Worker.self,
            Workflows.self,
            Agents.self,
            Projects.self,
            Wait.self,
            Hook.self,
            UpdateInstall.self,
        ],
    )
}
