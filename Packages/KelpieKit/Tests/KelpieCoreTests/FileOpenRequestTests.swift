import Foundation
@testable import KelpieCore
import Testing

/// One real path per file is what lets a second open find the tab that already holds it.
struct FileOpenRequestTests {
    private let home: String
    private let file: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        home = try #require(Folder.realPath(temporary.path))
        try FileManager.default.createDirectory(atPath: home + "/src", withIntermediateDirectories: true)
        file = home + "/src/main.swift"
        FileManager.default.createFile(atPath: file, contents: Data("let a = 1\n".utf8))
        try FileManager.default.createSymbolicLink(atPath: home + "/link.swift", withDestinationPath: file)
    }

    @Test func everySpellingOfOneFileGivesOnePath() throws {
        let spellings = [file, home + "/src/../src/main.swift", home + "/link.swift", "~/src/main.swift"]

        let paths = try Set(spellings.map { try FileOpenRequest(arguments: ["path": $0], home: home).path })

        #expect(paths == [file])
    }

    @Test func aPaneIsKept() throws {
        let request = try FileOpenRequest(arguments: ["path": file, "pane": "3"], home: home)

        #expect(request.pane == PaneID(rawValue: 3))
    }

    @Test(arguments: [
        (["path": "src/main.swift"], "path must be an absolute path"),
        (["path": "/no/such/file.swift"], "path is not an existing file"),
        (["path": "~/src"], "path is not an existing file"),
        ([:], "path is required"),
        (["path": "~/src/main.swift", "line": "3"], "unknown argument line"),
        (["path": "~/src/main.swift", "pane": "first"], "pane must be a pane ID from kelpie state"),
    ])
    func badArgumentsFailBeforeAnyTabOpens(arguments: [String: String], reason: String) {
        #expect(throws: CommandError.invalidArguments(reason)) { try FileOpenRequest(arguments: arguments, home: home) }
    }
}
