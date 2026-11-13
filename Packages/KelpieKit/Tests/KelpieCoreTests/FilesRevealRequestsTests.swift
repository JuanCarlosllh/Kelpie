import Foundation
import KelpieCore
import Testing

/// The socket reaches Show in Finder and Open With, so a path must name an entry that the Files section of the space could show.
struct FilesRevealRequestsTests {
    private let root: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        root = temporary.path
        try FileManager.default.createDirectory(atPath: root + "/src", withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: root + "/src/main.swift", contents: Data())
    }

    @Test func showInFinderSelectsTheEntryOrShowsTheFolderOfTheSpace() throws {
        #expect(try FilesShowInFinderRequest(arguments: ["path": root + "/src/../src/main.swift"], root: root).paths == [root + "/src/main.swift"])
        #expect(try FilesShowInFinderRequest(arguments: [:], root: root).paths.isEmpty)
    }

    @Test func showInFinderSelectsOneEntryPerLineOfPaths() throws {
        let request = try FilesShowInFinderRequest(arguments: ["paths": "\(root)/src/main.swift\n\(root)/src\n"], root: root)

        #expect(request.paths == [root + "/src/main.swift", root + "/src"])
    }

    @Test func openWithOpensTheEntryOrTheFolderOfTheSpace() throws {
        let request = try FilesOpenWithRequest(arguments: ["app": "dev.zed.Zed", "path": root + "/src"], root: root)

        #expect(request.editor.name == "Zed")
        #expect(request.path == root + "/src")
        #expect(try FilesOpenWithRequest(arguments: ["app": "dev.zed.Zed"], root: root).path == root)
    }

    @Test(arguments: [
        (["path": "src/main.swift"], "path must be an absolute path"),
        (["path": "/etc/hosts"], "path is outside the folder of the space"),
        (["path": "/ROOT/../etc"], "path is outside the folder of the space"),
        (["path": "/ROOT/src/gone.swift"], "path does not exist"),
        (["path": "/ROOT/src", "line": "3"], "unknown argument line"),
    ])
    func bothRefuseAPathTheFilesSectionCannotShow(arguments: [String: String], message: String) {
        let arguments = arguments.mapValues { $0.replacingOccurrences(of: "/ROOT", with: root) }

        #expect(throws: CommandError.invalidArguments(message)) { try FilesShowInFinderRequest(arguments: arguments, root: root) }
        #expect(throws: CommandError.invalidArguments(message)) {
            try FilesOpenWithRequest(arguments: arguments.merging(["app": "dev.zed.Zed"]) { $1 }, root: root)
        }
    }

    @Test(arguments: [
        (["path": "/ROOT/src", "paths": "/ROOT/src"], "pass path or paths, not both"),
        (["paths": "/ROOT/src\n/etc/hosts"], "path is outside the folder of the space"),
        (["paths": "/ROOT/src\nsrc/main.swift"], "paths must hold one absolute path per line"),
    ])
    func showInFinderRefusesAListItCannotShow(arguments: [String: String], message: String) {
        let arguments = arguments.mapValues { $0.replacingOccurrences(of: "/ROOT", with: root) }

        #expect(throws: CommandError.invalidArguments(message)) { try FilesShowInFinderRequest(arguments: arguments, root: root) }
    }
}
