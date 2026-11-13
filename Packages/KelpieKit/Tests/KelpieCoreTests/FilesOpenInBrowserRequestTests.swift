import Foundation
import KelpieCore
import Testing

/// The socket reaches Open in Browser, so it shows only a file of the Files section and lets the page read only that folder.
struct FilesOpenInBrowserRequestTests {
    private let root: String

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        root = temporary.path
        try FileManager.default.createDirectory(atPath: root + "/site", withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: root + "/site/index.html", contents: Data())
    }

    @Test func aFileInsideTheRootOpensWithReadAccessToTheRoot() throws {
        let request = try FilesOpenInBrowserRequest(arguments: ["path": root + "/site/../site/index.html"], root: root)

        #expect(request.page.url == URL(filePath: root + "/site/index.html"))
        #expect(request.page.folder == root)
    }

    @Test(arguments: [
        ([:], "path is required"),
        (["path": "site/index.html"], "path must be an absolute path"),
        (["path": "/etc/hosts"], "path is outside the folder of the space"),
        (["path": "/ROOT/../etc/hosts"], "path is outside the folder of the space"),
        (["path": "/ROOT/site/gone.html"], "path does not exist"),
        (["path": "/ROOT/site"], "path must be a file"),
        (["path": "/ROOT/site/index.html", "pane": "1"], "unknown argument pane"),
    ])
    func aPathTheFilesSectionCannotOpenIsRefused(arguments: [String: String], message: String) {
        let arguments = arguments.mapValues { $0.replacingOccurrences(of: "/ROOT", with: root) }

        #expect(throws: CommandError.invalidArguments(message)) { try FilesOpenInBrowserRequest(arguments: arguments, root: root) }
    }
}
