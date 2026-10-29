import Foundation
@testable import KelpieCore
import Testing

struct TerminalLaunchTests {
    private let home: String
    private let folder: String
    private let file: String

    init() throws {
        home = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        ).path
        folder = home + "/work"
        file = home + "/notes.txt"
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: file, contents: Data())
    }

    private func launch(_ arguments: [String: String], in start: String? = nil) throws(CommandError) -> TerminalLaunch {
        try TerminalLaunch(arguments: arguments, home: home, folder: start ?? home)
    }

    @Test func noArgumentsOpenTheLoginShellInTheStartFolder() throws {
        #expect(try launch([:]) == TerminalLaunch(command: nil, workingDirectory: home, environment: [:]))
        #expect(try launch([:], in: folder).workingDirectory == folder)
    }

    @Test func aMissingProjectFolderFailsUnlessCwdNamesAnotherFolder() throws {
        #expect(throws: CommandError.invalidArguments("the project folder is missing")) { try launch([:], in: "/no/such/project") }
        #expect(try launch(["cwd": folder], in: "/no/such/project").workingDirectory == folder)
    }

    @Test func tildeStillMeansHomeInsideAProject() throws {
        #expect(try launch(["cwd": "~"], in: folder).workingDirectory == home)
    }

    @Test func commandsAreKeptExactlySoShellQuotingSurvives() throws {
        #expect(try launch(["command": #"sh -c 'echo "a b"'"#]).command == #"sh -c 'echo "a b"'"#)
    }

    @Test func tildeExpandsToTheHomeFolder() throws {
        #expect(try launch(["cwd": "~/work"]).workingDirectory == folder)
        #expect(try launch(["cwd": "~"]).workingDirectory == home)
    }

    @Test func environmentEntriesUseThePrefixAndMayBeEmpty() throws {
        #expect(try launch(["env.FOO": "bar", "env.EMPTY": ""]).environment == ["FOO": "bar", "EMPTY": ""])
    }

    static let rejected: [([String: String], String)] = [
        (["cwd": "work"], "cwd must be an absolute path"),
        (["cwd": "/no/such/folder"], "cwd is not an existing folder"),
        (["env.": "x"], "env. needs a variable name"),
        (["env.1X": "x"], "env.1X is not a valid variable name"),
        (["env.A-B": "x"], "env.A-B is not a valid variable name"),
        (["command": ""], "command is empty"),
        (["shell": "zsh"], "unknown argument shell"),
    ]

    @Test(arguments: rejected)
    func invalidArgumentsNameTheKeyButNeverTheValue(arguments: [String: String], reason: String) {
        #expect(throws: CommandError.invalidArguments(reason)) { try launch(arguments) }
    }

    @Test func aFileIsNotAWorkingDirectory() {
        #expect(throws: CommandError.invalidArguments("cwd is not an existing folder")) { try launch(["cwd": file]) }
    }

    @Test func snapshotsListTerminalsByIDWhateverOrderTheyArrive() {
        let late = TerminalSnapshot(id: TerminalID(rawValue: 2), project: nil, title: "b", workingDirectory: "/", exitCode: nil, isFocused: false)
        let early = TerminalSnapshot(
            id: TerminalID(rawValue: 1),
            project: ProjectID(rawValue: 7),
            title: "a",
            workingDirectory: "/",
            exitCode: 0,
            isFocused: true,
        )

        let snapshot = AppSnapshot(version: "1", windows: [], terminals: [late, early])

        #expect(snapshot.terminals.map(\.id.rawValue) == [1, 2])
    }
}
