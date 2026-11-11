import Foundation

/// The orchestrator's own socket and the folder of the bundled `kelpie` tool, which only its terminals get.
public struct OrchestratorAccess: Sendable, Equatable {
    public let socket: String
    public let tools: String

    public init(socket: String, tools: String) {
        self.socket = socket
        self.tools = tools
    }
}

public struct TerminalLaunch: Sendable, Equatable {
    public let command: String?
    public let workingDirectory: String
    public let environment: [String: String]
    /// Apart from `environment`, which a socket can set and which never reaches a Kelpie socket.
    public let orchestrator: OrchestratorAccess?

    public init(command: String?, workingDirectory: String, environment: [String: String], orchestrator: OrchestratorAccess? = nil) {
        self.command = command
        self.workingDirectory = workingDirectory
        self.environment = environment
        self.orchestrator = orchestrator
    }

    public func reaching(_ access: OrchestratorAccess?) -> TerminalLaunch {
        TerminalLaunch(command: command, workingDirectory: workingDirectory, environment: environment, orchestrator: access)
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
