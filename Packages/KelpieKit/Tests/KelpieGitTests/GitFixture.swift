import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

/// A temporary folder for real repositories, with git cut off from the user's config.
struct GitFixture {
    static let isolated = [
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_AUTHOR_NAME": "Kelpie",
        "GIT_AUTHOR_EMAIL": "kelpie@example.invalid",
        "GIT_COMMITTER_NAME": "Kelpie",
        "GIT_COMMITTER_EMAIL": "kelpie@example.invalid",
    ]

    let folder: String
    let changes: GitChanges

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory,
            in: .userDomainMask,
            appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()),
            create: true,
        )
        folder = try #require(Folder.realPath(temporary.path))
        let environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        changes = GitChanges { environment }
    }

    @discardableResult
    func run(_ arguments: String..., in directory: String) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", directory] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw RepositorySetupFailure(status: process.terminationStatus) }
        return (String(bytes: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func write(_ text: String, to name: String, in repo: String) throws {
        try write(Data(text.utf8), to: name, in: repo)
    }

    func write(_ data: Data, to name: String, in repo: String) throws {
        let url = URL(fileURLWithPath: "\(repo)/\(name)")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    func commit(_ text: String, to name: String, in repo: String) throws {
        try write(text, to: name, in: repo)
        try run("add", name, in: repo)
        try run("commit", "-q", "-m", "write \(name)", in: repo)
    }

    /// main holds `a.txt`, and `feature` starts from it.
    func repository(main: String = "main") throws -> String {
        let repo = "\(folder)/app"
        try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
        try run("init", "-q", "-b", main, in: repo)
        try commit("one\ntwo\n", to: "a.txt", in: repo)
        try run("switch", "-q", "-c", "feature", in: repo)
        return repo
    }
}

struct RepositorySetupFailure: Error, Equatable {
    let status: Int32
}

extension GitWorktrees {
    @discardableResult
    func add(at path: String, start: WorktreeStart, in folder: String) async throws(WorktreeError) -> WorktreeAddition {
        try await add(at: path, start: start, checkout: .full, in: folder)
    }
}
