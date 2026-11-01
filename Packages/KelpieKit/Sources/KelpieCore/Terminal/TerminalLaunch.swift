import Foundation

public struct TerminalLaunch: Sendable, Equatable {
    public let command: String?
    public let workingDirectory: String
    public let environment: [String: String]

    public init(command: String?, workingDirectory: String, environment: [String: String]) {
        self.command = command
        self.workingDirectory = workingDirectory
        self.environment = environment
    }
}

public extension TerminalLaunch {
    static let environmentPrefix = "env."

    /// The agent first, then the login shell in its place, so quitting the agent keeps the tab.
    static func resuming(_ command: String, in folder: String) -> TerminalLaunch {
        TerminalLaunch(command: command + #"; s="${SHELL:-/bin/zsh}"; exec -a "-${s##*/}" "$s""#, workingDirectory: folder, environment: [:])
    }

    init(arguments: [String: String], home: String, folder: String) throws(CommandError) {
        var command: String?
        var workingDirectory: String?
        var environment: [String: String] = [:]
        for (key, value) in arguments {
            switch key {
            case "command":
                guard !value.isEmpty else { throw .invalidArguments("command is empty") }
                command = value
            case "cwd":
                workingDirectory = try Folder.existing(value, home: home, argument: "cwd")
            case _ where key.hasPrefix(Self.environmentPrefix):
                try environment[Self.variableName(key)] = value
            default:
                throw .invalidArguments("unknown argument \(key)")
            }
        }
        if workingDirectory == nil, !Folder.exists(folder) {
            throw .invalidArguments("the project folder is missing")
        }
        self.init(command: command, workingDirectory: workingDirectory ?? folder, environment: environment)
    }

    private static func variableName(_ key: String) throws(CommandError) -> String {
        let name = String(key.dropFirst(environmentPrefix.count))
        guard !name.isEmpty else { throw .invalidArguments("\(environmentPrefix) needs a variable name") }
        guard name.wholeMatch(of: /[A-Za-z_][A-Za-z0-9_]*/) != nil else {
            throw .invalidArguments("\(key) is not a valid variable name")
        }
        return name
    }
}
