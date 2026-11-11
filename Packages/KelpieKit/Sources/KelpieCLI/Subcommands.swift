import ArgumentParser
import Foundation
import KelpieControl
import KelpieCore

struct Ping: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Check that the app answers, and report its identity.")

    @OptionGroup var connection: Connection

    func run() {
        guard case let .pong(version, pid, bundlePath) = connection.send(.ping) else { return }
        Output.print(["version": version, "pid": String(pid), "bundlePath": bundlePath])
    }
}

struct State: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Print a snapshot of the app state.")

    @OptionGroup var connection: Connection

    func run() {
        let response = connection.send(.state)
        guard case let .state(snapshot) = response else { unexpected(response) }
        Output.print(snapshot)
    }
}

struct Commands: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "List the commands the app can run.")

    @OptionGroup var connection: Connection

    func run() {
        let response = connection.send(.commands)
        guard case let .commands(descriptors) = response else { unexpected(response) }
        Output.print(descriptors)
    }
}

struct Invoke: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Run a command, exactly as the menu would.")

    @Argument(help: "Command identifier, for example terminal.new.")
    var id: String

    @Argument(help: "Arguments as key=value pairs.")
    var arguments: [ArgumentPair] = []

    @OptionGroup var connection: Connection

    func run() {
        let pairs = Dictionary(arguments.map { ($0.key, $0.value) }, uniquingKeysWith: { _, last in last })
        let response = connection.send(.invoke(id: CommandID(rawValue: id), arguments: pairs))
        switch response {
        case let .invoked(invoked): Output.print(["invoked": invoked.rawValue])
        case let .answered(_, output): Output.print(output.payload)
        default: unexpected(response)
        }
    }
}

struct Screenshot: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Save a PNG of an app window as the window server draws it.")

    @Argument(help: "Where to write the PNG.")
    var path: String

    @Option(help: "Window number from kelpie state. Defaults to the frontmost window.")
    var window: Int?

    @OptionGroup var connection: Connection

    func run() {
        let response = connection.send(.screenshot(window: window))
        guard case let .screenshot(png) = response else { unexpected(response) }
        let url = URL(fileURLWithPath: path)
        do {
            try png.write(to: url)
        } catch {
            Output.fail(.screenshotWrite(path: url.path, reason: error.localizedDescription))
        }
        Output.print(["path": url.path, "bytes": String(png.count)])
    }
}

struct Text: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Print the text of a terminal, scrollback included.")

    @Option(help: "Terminal ID from kelpie state. Defaults to the selected terminal.")
    var terminal: Int?

    @Option(help: "Print only the last N lines.")
    var lines: Int?

    @OptionGroup var connection: Connection

    func validate() throws {
        if let lines, lines < 1 { throw ValidationError("--lines must be at least 1.") }
    }

    func run() {
        let response = connection.send(.terminalText(terminal: terminal.map(TerminalID.init(rawValue:)), lines: lines))
        guard case let .terminalText(text, truncated) = response else { unexpected(response) }
        Output.print(TerminalText(text: text, truncated: truncated))
    }
}
