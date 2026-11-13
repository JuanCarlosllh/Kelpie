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
        #expect(try FilesDuplicateRequest(arguments: ["path": root + "/src/main.swift"], root: root).paths == [root + "/src/main.swift"])
        #expect(try FilesDuplicateRequest(arguments: ["path": root + "/src/../src"], root: root).paths == [root + "/src"])
    }

    @Test func aListNamesOneEntryPerLineAndIsAnsweredWithAList() throws {
        let listed = try FilesDuplicateRequest(arguments: ["paths": "\(root)/src/main.swift\n\(root)/src"], root: root)
        let single = try FilesDuplicateRequest(arguments: ["path": root + "/src/main.swift"], root: root)

        #expect(listed.paths == [root + "/src/main.swift", root + "/src"])
        #expect(listed.answer(["/a copy", "/b copy"]) == .paths(["/a copy", "/b copy"]))
        #expect(single.answer(["/a copy"]) == .path("/a copy"))
    }

    @Test(arguments: [
        ([:], "paths is required"),
        (["path": "src/main.swift"], "path must be an absolute path"),
        (["path": "/etc/hosts"], "path is outside the folder of the space"),
        (["path": "/ROOT/src/gone.swift"], "path does not exist"),
        (["path": "/ROOT"], "path cannot be the folder of the space"),
        (["path": "/ROOT/src/.."], "path cannot be the folder of the space"),
        (["paths": "/ROOT/src\n/ROOT"], "path cannot be the folder of the space"),
        (["path": "/ROOT/src", "paths": "/ROOT/src"], "pass path or paths, not both"),
        (["path": "/ROOT/src", "name": "copy"], "unknown argument name"),
    ])
    func refusesAPathItCannotDuplicate(arguments: [String: String], message: String) {
        let arguments = arguments.mapValues { $0.replacingOccurrences(of: "/ROOT", with: root) }

        #expect(throws: CommandError.invalidArguments(message)) { try FilesDuplicateRequest(arguments: arguments, root: root) }
    }
}
