import AppKit
import Foundation
import KelpieCore
import KelpieEditor
import KelpieGit
@testable import KelpieUI
import Testing

@MainActor
struct DiffContentTests {
    private static let isolated = [
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_AUTHOR_NAME": "Kelpie",
        "GIT_AUTHOR_EMAIL": "kelpie@example.invalid",
        "GIT_COMMITTER_NAME": "Kelpie",
        "GIT_COMMITTER_EMAIL": "kelpie@example.invalid",
    ]

    private let repo: String
    private let kind: DiffKind

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory,
            in: .userDomainMask,
            appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()),
            create: true,
        )
        repo = try #require(Folder.realPath(temporary.path)) + "/app"
        let environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        kind = DiffKind(changes: GitChanges { environment })
        try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
        _ = try git("init", "-q", "-b", "main")
        try commit("one\ntwo\n", to: "a.txt")
        _ = try git("switch", "-q", "-c", "feature")
    }

    @discardableResult
    private func git(_ arguments: String...) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", repo] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        return (String(bytes: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func write(_ data: Data, to name: String) throws {
        try data.write(to: URL(fileURLWithPath: "\(repo)/\(name)"))
    }

    private func commit(_ text: String, to name: String) throws {
        try write(Data(text.utf8), to: name)
        try git("add", name)
        try git("commit", "-q", "-m", "write \(name)")
    }

    private func open(_ path: String, _ scope: DiffScope) async throws -> DiffContent {
        let content = try #require(kind.open(DiffTarget(root: repo, scope: scope).location) {} as? DiffContent)
        content.show(file: path)
        await content.loaded()
        return content
    }

    @Test func aDiffTabLoadsAndShowsItsHunksUnderItsFileAndScope() async throws {
        try write(Data("one\nTWO\n".utf8), to: "a.txt")

        let content = try await open("a.txt", .uncommitted)

        #expect(content.look.title == "a.txt · uncommitted")
        #expect(content.message == nil)
        #expect(content.diffView?.textView.string == "M  a.txt  +1 −1\n@@ -1,2 +1,2 @@\none\ntwo\nTWO\n")
        #expect(try content.text() == "@@ -1,2 +1,2 @@\n one\n-two\n+TWO\n")
    }

    @Test func aBinaryFileSaysWhyItIsNotShown() async throws {
        try write(Data([0x00, 0x01, 0x0A]), to: "blob.bin")

        let content = try await open("blob.bin", .uncommitted)

        #expect(content.message == "Binary file, not shown.")
        #expect(content.diffView == nil)
    }

    @Test func aCommitAnAmendRemovedSaysItLeftTheBranch() async throws {
        try commit("b\n", to: "b.txt")
        let amended = try git("rev-parse", "HEAD")
        try git("commit", "-q", "--amend", "-m", "reworded")

        let content = try await open("b.txt", .commit(amended))

        #expect(content.message == "This commit is no longer on the branch.")
    }

    @Test func aTabWhoseFolderIsGoneIsDroppedOnRestoreAndSaysSoWhenOpen() async throws {
        let location = DiffTarget(root: repo, scope: .branch).location
        try FileManager.default.removeItem(atPath: repo)

        #expect(!kind.exists(location))
        let content = try #require(kind.open(location) {} as? DiffContent)
        content.show(file: "a.txt")
        await content.loaded()
        #expect(content.message == "The folder is gone or is not a git repository.")
    }

    @Test func aReloadShowsTheNewWrite() async throws {
        try write(Data("one\nTWO\n".utf8), to: "a.txt")
        let content = try await open("a.txt", .uncommitted)
        try write(Data("one\nTWO\nthree\n".utf8), to: "a.txt")

        content.reload()
        await content.loaded()

        #expect(content.diffView?.textView.string.hasSuffix("TWO\nthree\n") == true)
    }

    @Test func aRetargetedTabShowsTheOtherFileAndAsksForANewTitle() async throws {
        try write(Data("one\nTWO\n".utf8), to: "a.txt")
        try write(Data("new\n".utf8), to: "n.txt")
        var titles = 0
        let content = try #require(kind.open(DiffTarget(root: repo, scope: .uncommitted).location) { titles += 1 } as? DiffContent)
        content.show(file: "a.txt")
        await content.loaded()

        content.retarget(DiffTarget(root: repo, scope: .uncommitted), file: "n.txt")
        await content.loaded()

        #expect(content.look.title == "n.txt · uncommitted")
        #expect(content.diffView?.textView.string == "?  n.txt  +1 −0\n@@ -0,0 +1,1 @@\nnew\n")
        #expect(titles > 0)
    }

    /// A layout saved before reviews named one file, and the tab restores showing it.
    @Test func aLocationSavedWithAFileOpensShowingThatFile() async throws {
        try write(Data("one\nTWO\n".utf8), to: "a.txt")
        let content = try #require(kind.open("diff:\(repo)?file=a.txt&scope=uncommitted") {} as? DiffContent)
        await content.loaded()

        #expect(content.target == DiffTarget(root: repo, scope: .uncommitted))
        #expect(content.look.title == "a.txt · uncommitted")
        #expect(content.diffView?.textView.string == "M  a.txt  +1 −1\n@@ -1,2 +1,2 @@\none\ntwo\nTWO\n")
    }
}
