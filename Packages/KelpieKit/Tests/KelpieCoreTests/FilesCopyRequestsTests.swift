import Foundation
import KelpieCore
import Testing

/// The socket reaches the copy commands, so they copy only an entry that the Files section of the space could show.
struct FilesCopyRequestsTests {
    private let root: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        root = temporary.path
        try FileManager.default.createDirectory(atPath: root + "/src", withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: root + "/src/main.swift", contents: Data())
    }

    @Test func copyNamesAFileOrAFolderInsideTheRoot() throws {
        #expect(try FilesCopyRequest(arguments: ["path": root + "/src/main.swift"], root: root).paths == [root + "/src/main.swift"])
        #expect(try FilesCopyRequest(arguments: ["path": root + "/src/../src"], root: root).paths == [root + "/src"])
    }

    @Test func bothTakeOnePathPerLine() throws {
        let paths = "\(root)/src/main.swift\n\(root)/src\n"

        #expect(try FilesCopyRequest(arguments: ["paths": paths], root: root).paths == [root + "/src/main.swift", root + "/src"])
        #expect(try FilesCopyPathRequest(arguments: ["paths": paths], root: root).text == "\(root)/src/main.swift\n\(root)/src")
        #expect(try FilesCopyPathRequest(arguments: ["paths": paths, "relative": "true"], root: root).text == "src/main.swift\nsrc")
    }

    @Test func copyPathGivesTheAbsolutePathOrThePathBelowTheRoot() throws {
        let file = root + "/src/main.swift"

        #expect(try FilesCopyPathRequest(arguments: ["path": file], root: root).text == file)
        #expect(try FilesCopyPathRequest(arguments: ["path": file, "relative": "false"], root: root).text == file)
        #expect(try FilesCopyPathRequest(arguments: ["path": file, "relative": "true"], root: root).text == "src/main.swift")
        #expect(try FilesCopyPathRequest(arguments: ["path": root, "relative": "true"], root: root).text == ".")
        #expect(throws: CommandError.invalidArguments("relative must be true or false")) {
            try FilesCopyPathRequest(arguments: ["path": file, "relative": "yes"], root: root)
        }
    }

    @Test(arguments: [
        ([:], "paths is required"),
        (["path": "src/main.swift"], "path must be an absolute path"),
        (["path": "/etc/hosts"], "path is outside the folder of the space"),
        (["path": "/ROOT/../etc"], "path is outside the folder of the space"),
        (["path": "/ROOT/src/gone.swift"], "path does not exist"),
        (["path": "/ROOT/src", "line": "3"], "unknown argument line"),
        (["path": "/ROOT/src", "paths": "/ROOT/src"], "pass path or paths, not both"),
        (["paths": "/ROOT/src\n/etc/hosts"], "path is outside the folder of the space"),
    ])
    func bothRefuseAPathTheFilesSectionCannotShow(arguments: [String: String], message: String) {
        let arguments = arguments.mapValues { $0.replacingOccurrences(of: "/ROOT", with: root) }

        #expect(throws: CommandError.invalidArguments(message)) { try FilesCopyRequest(arguments: arguments, root: root) }
        #expect(throws: CommandError.invalidArguments(message)) { try FilesCopyPathRequest(arguments: arguments, root: root) }
    }
}
