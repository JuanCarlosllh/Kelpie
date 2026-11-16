import Foundation
import KelpieCore
import Testing

/// The socket reaches files.move, so it moves only entries below the folder of the space into a folder of that space.
struct FilesMoveRequestTests {
    private let root: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        root = temporary.path
        try FileManager.default.createDirectory(atPath: root + "/src/lib", withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: root + "/docs", withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: root + "/src/main.swift", contents: Data())
        FileManager.default.createFile(atPath: root + "/README.md", contents: Data())
    }

    @Test func aMoveNamesOnePathPerLineAndTheTargetFolder() throws {
        let request = try FilesMoveRequest(
            arguments: ["paths": "\(root)/src/../src/main.swift\n\(root)/README.md\n", "into": root + "/docs/."], root: root,
        )

        #expect(request.paths == [root + "/src/main.swift", root + "/README.md"])
        #expect(request.folder == root + "/docs")
    }

    @Test func aSinglePathStillNamesOneEntryAndTheRootCanReceive() throws {
        let request = try FilesMoveRequest(arguments: ["path": root + "/src/main.swift", "into": root], root: root)

        #expect(request.paths == [root + "/src/main.swift"])
        #expect(request.folder == root)
    }

    @Test func entriesAlreadyInTheTargetStayAndTheAnswerKeepsTheGivenOrder() throws {
        let request = try FilesMoveRequest(arguments: ["paths": "\(root)/README.md\n\(root)/src/main.swift", "into": root], root: root)

        #expect(request.moving == [root + "/src/main.swift"])
        #expect(request.answer(moved: [root + "/main.swift"]) == [root + "/README.md", root + "/main.swift"])
    }

    @Test func aMoveOfEntriesAllInTheTargetMovesNothingAndAnswersWithThemUnchanged() throws {
        let request = try FilesMoveRequest(arguments: ["paths": "\(root)/src/main.swift\n\(root)/src/lib", "into": root + "/src"], root: root)

        #expect(request.moving.isEmpty)
        #expect(request.answer(moved: []) == [root + "/src/main.swift", root + "/src/lib"])
    }

    @Test func aFolderListedWithAnEntryInsideItMovesAsOne() throws {
        let request = try FilesMoveRequest(arguments: ["paths": "\(root)/src/main.swift\n\(root)/src", "into": root + "/docs"], root: root)

        #expect(request.moving == [root + "/src"])
        #expect(request.answer(moved: [root + "/docs/src"]) == [root + "/docs/src"])
    }

    @Test(arguments: [
        (["into": "/ROOT/docs"], "path is required"),
        (["paths": "\n\n", "into": "/ROOT/docs"], "paths holds no path"),
        (["paths": "/ROOT/README.md\nsrc/main.swift", "into": "/ROOT/docs"], "path must be an absolute path"),
        (["path": "/ROOT/README.md", "paths": "/ROOT/README.md", "into": "/ROOT/docs"], "pass path or paths, not both"),
        (["paths": "/ROOT/README.md\n/etc/hosts", "into": "/ROOT/docs"], "path is outside the folder of the space"),
        (["paths": "/ROOT/src/gone.swift", "into": "/ROOT/docs"], "path does not exist"),
        (["paths": "/ROOT", "into": "/ROOT/docs"], "path cannot be the folder of the space"),
        (["paths": "/ROOT/README.md"], "into is required"),
        (["paths": "/ROOT/README.md", "into": "docs"], "into must be a folder inside the folder of the space"),
        (["paths": "/ROOT/README.md", "into": "/tmp"], "into must be a folder inside the folder of the space"),
        (["paths": "/ROOT/README.md", "into": "/ROOT/src/main.swift"], "into must be a folder inside the folder of the space"),
        (["paths": "/ROOT/README.md", "into": "/ROOT/gone"], "into must be a folder inside the folder of the space"),
        (["paths": "/ROOT/src", "into": "/ROOT/src/lib"], "into cannot be a moved folder or lie inside one"),
        (["paths": "/ROOT/src", "into": "/ROOT/src"], "into cannot be a moved folder or lie inside one"),
        (["paths": "/ROOT/README.md", "into": "/ROOT/docs", "force": "true"], "unknown argument force"),
    ])
    func aMoveRefusesWhatTheFilesSectionMustNotMove(arguments: [String: String], message: String) {
        let arguments = arguments.mapValues { $0.replacingOccurrences(of: "/ROOT", with: root) }

        #expect(throws: CommandError.invalidArguments(message)) { try FilesMoveRequest(arguments: arguments, root: root) }
    }
}
