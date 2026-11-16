import Foundation
import KelpieCore
import Testing

/// The socket reaches files.newFile and files.newFolder, so they create only in a folder that the Files section could show.
struct FilesNewRequestTests {
    private let root: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        root = temporary.path
        try FileManager.default.createDirectory(atPath: root + "/src", withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: root + "/src/main.swift", contents: Data())
    }

    @Test func withoutAPathTheEntryLandsInTheRoot() throws {
        #expect(try FilesNewRequest(arguments: [:], root: root).folder == root)
    }

    @Test func aPathNamesAFolderInsideTheRoot() throws {
        #expect(try FilesNewRequest(arguments: ["path": root + "/src/../src"], root: root).folder == root + "/src")
        #expect(try FilesNewRequest(arguments: ["path": root], root: root).folder == root)
    }

    @Test(arguments: [
        (["path": "src"], "path must be an absolute path"),
        (["path": "/etc"], "path is outside the folder of the space"),
        (["path": "/ROOT/gone"], "path does not exist"),
        (["path": "/ROOT/src/main.swift"], "path must be a folder"),
        (["path": "/ROOT/src", "name": "a"], "unknown argument name"),
    ])
    func aNewEntryRefusesAPlaceTheFilesSectionCannotShow(arguments: [String: String], message: String) {
        let arguments = arguments.mapValues { $0.replacingOccurrences(of: "/ROOT", with: root) }

        #expect(throws: CommandError.invalidArguments(message)) { try FilesNewRequest(arguments: arguments, root: root) }
    }
}
