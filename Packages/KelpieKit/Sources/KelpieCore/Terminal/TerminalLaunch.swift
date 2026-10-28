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

    init(arguments: [String: String], home: String) throws(CommandError) {
        var command: String?
        var workingDirectory = home
        var environment: [String: String] = [:]
        for (key, value) in arguments {
            switch key {
            case "command":
                guard !value.isEmpty else { throw .invalidArguments("command is empty") }
                command = value
            case "cwd":
                workingDirectory = try Self.folder(value, home: home)
            case _ where key.hasPrefix(Self.environmentPrefix):
                try environment[Self.variableName(key)] = value
            default:
                throw .invalidArguments("unknown argument \(key)")
            }
        }
        self.init(command: command, workingDirectory: workingDirectory, environment: environment)
    }

    private static func folder(_ path: String, home: String) throws(CommandError) -> String {
        let expanded = path == "~" ? home : path.hasPrefix("~/") ? home + path.dropFirst() : path
        guard expanded.hasPrefix("/") else { throw .invalidArguments("cwd must be an absolute path") }
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: expanded, isDirectory: &isFolder), isFolder.boolValue else {
            throw .invalidArguments("cwd is not an existing folder")
        }
        return expanded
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
