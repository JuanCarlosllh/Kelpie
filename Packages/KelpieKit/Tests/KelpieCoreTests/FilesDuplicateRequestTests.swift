import Foundation
import KelpieCore
import Testing

/// The socket reaches files.duplicate, so it copies only an entry below the folder of the space, never the folder itself.
struct FilesDuplicateRequestTests {
    private let root: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        root = temporary.path
        try FileManager.default.createDirectory(atPath: root + "/src", withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: root + "/src/main.swift", contents: Data())
    }

    @Test func namesAFileOrAFolderBelowTheRoot() throws {
        #expect(try FilesDuplicateRequest(arguments: ["path": root + "/src/main.swift"], root: root).path == root + "/src/main.swift")
        #expect(try FilesDuplicateRequest(arguments: ["path": root + "/src/../src"], root: root).path == root + "/src")
    }

    @Test(arguments: [
        ([:], "path is required"),
        (["path": "src/main.swift"], "path must be an absolute path"),
        (["path": "/etc/hosts"], "path is outside the folder of the space"),
        (["path": "/ROOT/src/gone.swift"], "path does not exist"),
        (["path": "/ROOT"], "path cannot be the folder of the space"),
        (["path": "/ROOT/src/.."], "path cannot be the folder of the space"),
        (["path": "/ROOT/src", "name": "copy"], "unknown argument name"),
    ])
    func refusesAPathItCannotDuplicate(arguments: [String: String], message: String) {
        let arguments = arguments.mapValues { $0.replacingOccurrences(of: "/ROOT", with: root) }

        #expect(throws: CommandError.invalidArguments(message)) { try FilesDuplicateRequest(arguments: arguments, root: root) }
    }
}
