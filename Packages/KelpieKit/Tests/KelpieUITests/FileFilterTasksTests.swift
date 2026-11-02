import Foundation
import KelpieCore
import KelpieGit
@testable import KelpieUI
import Testing

/// Typing must show the files of the space that match, the last keystroke must win, and Refresh must see new files.
@MainActor
struct FileFilterTasksTests {
    private let root: String
    private let model = WorkspaceModel()
    private let tasks: FileFilterTasks

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        root = try #require(Folder.realPath(temporary.path))
        let environment = ProcessInfo.processInfo.environment.merging(["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"]) { _, new in new }
        let git = Process()
        git.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        git.arguments = ["git", "-C", root, "init", "-q", "-b", "main"]
        git.environment = environment
        try git.run()
        git.waitUntilExit()
        for path in ["src/SetAsDefault.tsx", "src/other.swift", "docs/guide.md"] {
            try Self.make(path, in: root)
        }
        tasks = FileFilterTasks(model: model, folders: GitFolders { environment })
    }

    private static func make(_ path: String, in root: String) throws {
        let url = URL(filePath: "\(root)/\(path)")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x\n".utf8).write(to: url)
    }

    private func filter(_ query: String, rereading: Bool = false) async {
        await tasks.filter(query, root: root, visibility: FileVisibility(), rereading: rereading).value
    }

    @Test func aQueryShowsTheMatchesUnderTheirFolders() async {
        await filter("asd")

        #expect(model.fileFilter.query == "asd")
        #expect(model.fileFilter.results?.rows(limit: 10) == ["src/", "src/SetAsDefault.tsx"])
        #expect(model.fileFilter.total == 1)
        #expect(!model.fileFilter.isListing)
    }

    @Test func clearingTheQueryDropsTheResults() async {
        await filter("asd")
        await filter(" ")

        #expect(model.fileFilter.results == nil)
        #expect(model.fileFilter.query == " ")
    }

    @Test func theLastQueryWins() async {
        let first = tasks.filter("set", root: root, visibility: FileVisibility())
        let second = tasks.filter("guide", root: root, visibility: FileVisibility())
        await first.value
        await second.value

        #expect(model.fileFilter.query == "guide")
        #expect(model.fileFilter.results?.rows(limit: 10) == ["docs/", "docs/guide.md"])
    }

    /// Typing more reuses the listing, so only Refresh or a new search sees a file made meanwhile.
    @Test func refreshReadsTheFolderAgain() async throws {
        await filter("new")
        try Self.make("new.txt", in: root)

        await filter("ne")
        #expect(model.fileFilter.total == 0)

        await filter("ne", rereading: true)
        #expect(model.fileFilter.results?.rows(limit: 10) == ["new.txt"])
    }

    /// Swapping the list for a spinner and back made it flicker, so a read leaves the last results on screen.
    @Test func aReadKeepsTheLastResultsOnScreenUntilTheNewOnesArrive() async {
        await filter("set")

        let reading = tasks.filter("set", root: root, visibility: FileVisibility(), rereading: true)

        #expect(model.fileFilter.isListing)
        #expect(model.fileFilter.results?.rows(limit: 10) == ["src/", "src/SetAsDefault.tsx"])
        await reading.value
        #expect(!model.fileFilter.isListing)
    }

    /// Results of another space would open its files from here, so they go at once and the new space's tree shows.
    @Test func anotherSpaceDropsTheResultsOfTheLastOne() async throws {
        await filter("set")
        let other = try #require(Folder.realPath(FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        ).path))
        try Self.make("SetUp.md", in: other)

        let reading = tasks.filter("set", root: other, visibility: FileVisibility())

        #expect(model.fileFilter.results == nil)
        await reading.value
        #expect(model.fileFilter.results?.root == other)
        #expect(model.fileFilter.results?.rows(limit: 10) == ["SetUp.md"])
    }
}
