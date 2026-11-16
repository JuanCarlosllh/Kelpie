import Foundation
import KelpieCore
import Testing

/// The socket reaches files.rename, so it renames only an entry that the Files section of the space could show.
struct FilesRenameRequestTests {
    private let root: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        root = temporary.path
        try FileManager.default.createDirectory(atPath: root + "/src", withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: root + "/src/main.swift", contents: Data())
    }

    @Test func aRenameNamesAnEntryInsideTheRootAndItsNewName() throws {
        let request = try FilesRenameRequest(arguments: ["path": root + "/src/../src/main.swift", "name": "app.swift"], root: root)

        #expect(request.path == root + "/src/main.swift")
        #expect(request.name == "app.swift")
    }

    @Test(arguments: [
        (["name": "a"], "path is required"),
        (["path": "src/main.swift", "name": "a"], "path must be an absolute path"),
        (["path": "/etc/hosts", "name": "a"], "path is outside the folder of the space"),
        (["path": "/ROOT/src/gone.swift", "name": "a"], "path does not exist"),
        (["path": "/ROOT", "name": "a"], "path cannot be the folder of the space"),
        (["path": "/ROOT/src/..", "name": "a"], "path cannot be the folder of the space"),
        (["path": "/ROOT/src"], "name is required"),
        (["path": "/ROOT/src", "name": "a", "line": "3"], "unknown argument line"),
    ])
    func aRenameRefusesWhatTheFilesSectionCannotRename(arguments: [String: String], message: String) {
        let arguments = arguments.mapValues { $0.replacingOccurrences(of: "/ROOT", with: root) }

        #expect(throws: CommandError.invalidArguments(message)) { try FilesRenameRequest(arguments: arguments, root: root) }
    }
}
