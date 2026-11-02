import AppKit
import Foundation
import KelpieCore
import KelpieGit
@testable import KelpieUI
import Testing

/// The gutter shows what the branch changed in the open file, and follows typing before it is saved.
@MainActor
struct FileContentMarksTests {
    private static let isolated = [
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_AUTHOR_NAME": "Kelpie",
        "GIT_AUTHOR_EMAIL": "kelpie@example.invalid",
        "GIT_COMMITTER_NAME": "Kelpie",
        "GIT_COMMITTER_EMAIL": "kelpie@example.invalid",
    ]

    private let repo: String
    private let kind: FileKind

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory,
            in: .userDomainMask,
            appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()),
            create: true,
        )
        repo = try #require(Folder.realPath(temporary.path)) + "/app"
        let environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        kind = FileKind(changes: GitChanges { environment })
        try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
        try Data("one\ntwo\n".utf8).write(to: URL(fileURLWithPath: "\(repo)/a.txt"))
        try git("init", "-q", "-b", "main")
        try git("add", "a.txt")
        try git("commit", "-q", "-m", "first")
        try git("switch", "-q", "-c", "feature")
    }

    private func git(_ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", repo] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }

    private func open(_ name: String) async throws -> FileContent {
        let content = try #require(kind.open("\(repo)/\(name)") {} as? FileContent)
        await content.marksSettled()
        return content
    }

    @Test func aTypedLineIsMarkedAddedOnceTypingStops() async throws {
        let content = try await open("a.txt")
        #expect(content.changeMarks.isEmpty)
        let textView = try #require(content.focusTarget as? NSTextView)

        textView.insertText("new\n", replacementRange: NSRange(location: 0, length: 0))
        await content.marksSettled()

        #expect(content.changeMarks == [LineMark(kind: .added, line: 1, count: 1, oldLines: [])])
    }

    @Test func aFileTheBranchAddedIsMarkedAddedWhole() async throws {
        try Data("a\nb\n".utf8).write(to: URL(fileURLWithPath: "\(repo)/new.txt"))

        let content = try await open("new.txt")

        #expect(content.changeMarks == [LineMark(kind: .added, line: 1, count: 2, oldLines: [])])
    }
}
