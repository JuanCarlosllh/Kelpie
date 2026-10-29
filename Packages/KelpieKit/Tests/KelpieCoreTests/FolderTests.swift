import Foundation
@testable import KelpieCore
import Testing

struct FolderTests {
    private let home: String
    private let work: String

    init() throws {
        home = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        ).path
        work = home + "/Work"
        try FileManager.default.createDirectory(atPath: work, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: home + "/link", withDestinationPath: work)
        FileManager.default.createFile(atPath: home + "/notes.txt", contents: Data())
    }

    @Test func everySpellingOfOneFolderGivesOnePathSoProjectsAreNotAddedTwice() throws {
        let spellings = [work, work + "/", home + "/link", work + "/../Work", home + "/work", "~/Work"]

        let resolved = try Set(spellings.map { try Folder.canonical($0, home: home) })

        #expect(resolved.count == 1)
        #expect(resolved.first?.hasSuffix("/Work") == true)
    }

    @Test func systemSymlinksResolveToTheirRealFolder() throws {
        #expect(try Folder.canonical("/tmp", home: home) == "/private/tmp")
    }

    @Test(arguments: [
        ("notes.txt", "path must be an absolute path"),
        ("/no/such/folder", "path is not an existing folder"),
    ])
    func badPathsAreRejectedWithoutEchoingThePath(path: String, reason: String) {
        #expect(throws: CommandError.invalidArguments(reason)) { try Folder.canonical(path, home: home) }
    }

    @Test func aFileIsNotAProjectFolder() {
        #expect(throws: CommandError.invalidArguments("path is not an existing folder")) {
            try Folder.canonical(home + "/notes.txt", home: home)
        }
    }

    @Test func projectAddNeedsExactlyAPath() throws {
        #expect(try Folder.target(in: ["path": work], home: home).hasSuffix("/Work"))
        #expect(throws: CommandError.invalidArguments("path is required")) { try Folder.target(in: [:], home: home) }
        #expect(throws: CommandError.invalidArguments("unknown argument name")) {
            try Folder.target(in: ["path": work, "name": "x"], home: home)
        }
    }
}
