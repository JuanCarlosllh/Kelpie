import Foundation
import KelpieCore
import Testing

/// A link shows as a row, so the commands that change the entry act on the link, and the ones that read it follow it only inside the folder.
struct FilesLinkRequestsTests {
    private let root: String

    /// The root is itself a link, as `/tmp` is to `/private/tmp`.
    init() throws {
        let base = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        ).path
        let disk = FileManager.default
        try disk.createDirectory(atPath: base + "/real/src", withIntermediateDirectories: true)
        try disk.createDirectory(atPath: base + "/elsewhere", withIntermediateDirectories: true)
        disk.createFile(atPath: base + "/real/src/main.swift", contents: Data())
        disk.createFile(atPath: base + "/elsewhere/secret.txt", contents: Data())
        try disk.createSymbolicLink(atPath: base + "/root", withDestinationPath: base + "/real")
        try disk.createSymbolicLink(atPath: base + "/real/src/dangling", withDestinationPath: base + "/real/src/gone.swift")
        try disk.createSymbolicLink(atPath: base + "/real/src/inside", withDestinationPath: "main.swift")
        try disk.createSymbolicLink(atPath: base + "/real/src/outside", withDestinationPath: base + "/elsewhere/secret.txt")
        try disk.createSymbolicLink(atPath: base + "/real/src/away", withDestinationPath: base + "/elsewhere")
        root = base + "/root"
    }

    @Test(arguments: ["/src/dangling", "/src/outside", "/src/away"])
    func renameDuplicateAndTrashActOnTheLinkItself(link: String) throws {
        let path = root + link

        #expect(try FilesRenameRequest(arguments: ["path": path, "name": "renamed"], root: root).path == path)
        #expect(try FilesDuplicateRequest(arguments: ["path": path], root: root).paths == [path])
        #expect(try FilesTrashRequest(arguments: ["path": path], root: root).paths == [path])
    }

    @Test func theReadingCommandsFollowALinkInsideTheFolder() throws {
        let path = root + "/src/inside"

        #expect(try FilesCopyRequest(arguments: ["path": path], root: root).paths == [path])
        #expect(try FilesCopyPathRequest(arguments: ["path": path], root: root).text == path)
        #expect(try FilesOpenInBrowserRequest(arguments: ["path": path], root: root).page.url == URL(filePath: path))
        #expect(try FilesOpenWithRequest(arguments: ["app": "dev.zed.Zed", "path": path], root: root).path == path)
        #expect(try FilesShowInFinderRequest(arguments: ["path": path], root: root).paths == [path])
    }

    @Test(arguments: [
        ("/src/outside", "path leads outside the folder of the space"),
        ("/src/away/secret.txt", "path leads outside the folder of the space"),
        ("/src/dangling", "path is a broken link"),
    ])
    func theReadingCommandsRefuseALinkTheyCannotFollowInside(link: String, message: String) {
        let arguments = ["path": root + link]
        let refused = CommandError.invalidArguments(message)

        #expect(throws: refused) { try FilesCopyRequest(arguments: arguments, root: root) }
        #expect(throws: refused) { try FilesCopyPathRequest(arguments: arguments, root: root) }
        #expect(throws: refused) { try FilesOpenInBrowserRequest(arguments: arguments, root: root) }
        #expect(throws: refused) { try FilesOpenWithRequest(arguments: arguments.merging(["app": "dev.zed.Zed"]) { $1 }, root: root) }
        #expect(throws: refused) { try FilesShowInFinderRequest(arguments: arguments, root: root) }
    }
}
