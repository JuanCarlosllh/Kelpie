import Foundation
import KelpieCore
import Testing

/// The socket reaches files.trash, so it trashes only an entry below the folder of the space and never the folder itself.
struct FilesTrashRequestTests {
    private let root: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        root = temporary.path
        try FileManager.default.createDirectory(atPath: root + "/src", withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: root + "/src/main.swift", contents: Data())
    }

    @Test func itNamesAFileOrAFolderBelowTheRoot() throws {
        #expect(try FilesTrashRequest(arguments: ["path": root + "/src/main.swift"], root: root).paths == [root + "/src/main.swift"])
        #expect(try FilesTrashRequest(arguments: ["path": root + "/src/../src"], root: root).paths == [root + "/src"])
    }

    @Test func aListNamesOneEntryPerLine() throws {
        FileManager.default.createFile(atPath: root + "/README.md", contents: Data())

        let request = try FilesTrashRequest(arguments: ["paths": "\(root)/src/main.swift\n\(root)/README.md\n"], root: root)

        #expect(request.paths == [root + "/src/main.swift", root + "/README.md"])
    }

    @Test func aFolderListedWithAnEntryInsideItIsTrashedAsOne() throws {
        let request = try FilesTrashRequest(arguments: ["paths": "\(root)/src/main.swift\n\(root)/src"], root: root)

        #expect(request.paths == [root + "/src"])
    }

    @Test(arguments: [
        ([:], "path is required"),
        (["path": "src/main.swift"], "path must be an absolute path"),
        (["path": "/etc/hosts"], "path is outside the folder of the space"),
        (["path": "/ROOT/src/gone.swift"], "path does not exist"),
        (["path": "/ROOT"], "path cannot be the folder of the space"),
        (["path": "/ROOT/src/.."], "path cannot be the folder of the space"),
        (["paths": "/ROOT/src\n/ROOT"], "path cannot be the folder of the space"),
        (["path": "/ROOT/src", "paths": "/ROOT/src"], "pass path or paths, not both"),
        (["path": "/ROOT/src", "force": "true"], "unknown argument force"),
    ])
    func itRefusesWhatTheFilesSectionMustNotTrash(arguments: [String: String], message: String) {
        let arguments = arguments.mapValues { $0.replacingOccurrences(of: "/ROOT", with: root) }

        #expect(throws: CommandError.invalidArguments(message)) { try FilesTrashRequest(arguments: arguments, root: root) }
    }
}
