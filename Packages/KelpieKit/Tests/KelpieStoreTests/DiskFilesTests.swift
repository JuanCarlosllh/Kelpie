import Foundation
import KelpieCore
import KelpieStore
import Testing

struct DiskFilesTests {
    private let folder: String
    private let disk: any FileChanging = DiskFiles()

    init() throws {
        folder = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        ).path
    }

    private func write(_ name: String, _ text: String = "") throws {
        try Data(text.utf8).write(to: URL(fileURLWithPath: folder + "/" + name))
    }

    private func read(_ name: String) throws -> String {
        try String(contentsOfFile: folder + "/" + name, encoding: .utf8)
    }

    private func isFolder(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    @Test func aNewFileIsAnEmptyUntitledFileThenANumberedOne() async throws {
        let first = try await disk.createFile(in: folder)
        let second = try await disk.createFile(in: folder)

        #expect(first == folder + "/untitled")
        #expect(second == folder + "/untitled 2")
        #expect(try read("untitled").isEmpty)
        #expect(!isFolder(second))
    }

    @Test func aNewFolderIsAnUntitledFolderThenANumberedOne() async throws {
        let first = try await disk.createFolder(in: folder)
        let second = try await disk.createFolder(in: folder)

        #expect(first == folder + "/untitled folder")
        #expect(second == folder + "/untitled folder 2")
        #expect(isFolder(first) && isFolder(second))
    }

    @Test func creatingInAFolderThatIsGoneFailsClearly() async {
        await #expect(throws: FileChangeError.missing(folder + "/gone")) { try await disk.createFile(in: folder + "/gone") }
        await #expect(throws: FileChangeError.missing(folder + "/gone")) { try await disk.createFolder(in: folder + "/gone") }
    }

    @Test func aDuplicateSitsBesideTheOriginalWithItsContent() async throws {
        try write("notes.md", "# Notes")

        let first = try await disk.duplicate(folder + "/notes.md")
        let second = try await disk.duplicate(folder + "/notes.md")

        #expect(first == folder + "/notes copy.md")
        #expect(second == folder + "/notes copy 2.md")
        #expect(try read("notes copy 2.md") == "# Notes")
        #expect(try read("notes.md") == "# Notes")
    }

    @Test func aDuplicatedFolderCopiesWhatItHolds() async throws {
        try FileManager.default.createDirectory(atPath: folder + "/docs.d", withIntermediateDirectories: false)
        try write("docs.d/guide.md", "guide")

        let copy = try await disk.duplicate(folder + "/docs.d")

        #expect(copy == folder + "/docs.d copy")
        #expect(try read("docs.d copy/guide.md") == "guide")
    }

    @Test func duplicatingAnEntryThatIsGoneFailsClearly() async {
        await #expect(throws: FileChangeError.missing(folder + "/gone.md")) { try await disk.duplicate(folder + "/gone.md") }
    }

    @Test func aRenameMovesTheEntryAndReturnsItsNewPath() async throws {
        try write("draft.md", "draft")

        let renamed = try await disk.rename(folder + "/draft.md", to: "final.md")

        #expect(renamed == folder + "/final.md")
        #expect(try read("final.md") == "draft")
        #expect(!FileManager.default.fileExists(atPath: folder + "/draft.md"))
    }

    @Test func aRenameNeverOverwritesAnotherEntry() async throws {
        try write("a.md", "a")
        try write("b.md", "b")

        await #expect(throws: FileChangeError.nameTaken("b.md")) { try await disk.rename(folder + "/a.md", to: "b.md") }
        #expect(try read("b.md") == "b")
        #expect(try read("a.md") == "a")
    }

    @Test(arguments: [("", FileChangeError.emptyName), ("x/y", .slashInName), ("..", .reservedName(".."))])
    func aRenameToAnInvalidNameIsRefused(name: String, error: FileChangeError) async throws {
        try write("a.md")

        await #expect(throws: error) { try await disk.rename(folder + "/a.md", to: name) }
        #expect(FileManager.default.fileExists(atPath: folder + "/a.md"))
    }

    @Test func aRenameMayChangeOnlyTheCase() async throws {
        try write("readme.md", "text")

        let renamed = try await disk.rename(folder + "/readme.md", to: "README.md")

        #expect(renamed == folder + "/README.md")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder) == ["README.md"])
    }

    @Test func renamingAnEntryThatIsGoneFailsClearly() async {
        await #expect(throws: FileChangeError.missing(folder + "/gone.md")) { try await disk.rename(folder + "/gone.md", to: "new.md") }
    }

    @Test func trashingMovesTheEntryToTheTrash() async throws {
        try write("old.md", "old")

        let trashed = try #require(try await disk.trash(folder + "/old.md"))
        defer { try? FileManager.default.removeItem(atPath: trashed) }

        #expect(!FileManager.default.fileExists(atPath: folder + "/old.md"))
        #expect(try String(contentsOfFile: trashed, encoding: .utf8) == "old")
    }

    @Test func trashingAnEntryThatIsGoneFailsClearly() async {
        await #expect(throws: FileChangeError.missing(folder + "/gone.md")) { try await disk.trash(folder + "/gone.md") }
    }
}
