import Foundation
import KelpieStore
import Testing

/// Images pasted into a conversation outside the orchestrator wait in a folder Kelpie owns, never in the user's worktree.
struct ImageFolderTests {
    private let root: URL

    init() throws {
        root = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
    }

    @Test func anImageIsSavedInTheFolderWithItsExtension() throws {
        let images = ImageFolder(path: root.appending(path: "images").path)

        let path = try images.save(Data([1, 2, 3]), fileExtension: "png")

        #expect(path.hasPrefix(images.path + "/") && path.hasSuffix(".png"))
        #expect(try Data(contentsOf: URL(fileURLWithPath: path)) == Data([1, 2, 3]))
    }

    @Test func imagesOlderThanThirtyDaysGoOnTheNextSave() throws {
        let images = ImageFolder(path: root.appending(path: "images").path)
        let old = try images.save(Data([1]), fileExtension: "png")
        let recent = try images.save(Data([2]), fileExtension: "png")
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-31 * 24 * 3600)], ofItemAtPath: old)

        _ = try images.save(Data([3]), fileExtension: "png")

        #expect(!FileManager.default.fileExists(atPath: old))
        #expect(FileManager.default.fileExists(atPath: recent))
    }

    @Test(arguments: [
        (["KELPIE_CONVERSATION_IMAGES": "/tmp/i"], "/tmp/i"),
        (["KELPIE_CONVERSATION_IMAGES": ""], "/Users/me/Library/Application Support/Kelpie/conversation-images-debug"),
    ])
    func theFolderComesFromTheEnvironmentOrOnePerVariant(environment: [String: String], expected: String) {
        #expect(ImageFolder.resolve(environment: environment, home: "/Users/me", variant: "debug").path == expected)
    }
}
