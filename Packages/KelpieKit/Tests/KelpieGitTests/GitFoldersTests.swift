import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

/// The tree must know what git ignores, or build output and dependencies bury the code, and must still list a folder without git.
struct GitFoldersTests {
    private static let isolated = [
        "GIT_CONFIG_GLOBAL": "/dev/null",
        "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_AUTHOR_NAME": "Kelpie",
        "GIT_AUTHOR_EMAIL": "kelpie@example.invalid",
        "GIT_COMMITTER_NAME": "Kelpie",
        "GIT_COMMITTER_EMAIL": "kelpie@example.invalid",
    ]

    private let folder: String
    private let reader: GitFolders

    init() throws {
        let temporary = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: URL(fileURLWithPath: NSTemporaryDirectory()), create: true,
        )
        folder = try #require(Folder.realPath(temporary.path))
        let environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        reader = GitFolders { environment }
    }

    private func make(_ path: String, folder isFolder: Bool = false) throws {
        if isFolder {
            try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        } else {
            try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            try Data("x\n".utf8).write(to: URL(filePath: path))
        }
    }

    private func git(_ arguments: String..., in directory: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", directory] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging(Self.isolated) { _, new in new }
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }

    private func names(in path: String) async -> [String] {
        await reader.entries(of: path).map(\.name).sorted()
    }

    private func ignoredNames(in path: String) async -> [String] {
        await reader.entries(of: path).filter(\.isIgnored).map(\.name).sorted()
    }

    /// A toggle shows ignored files without reading the disk again, so the listing keeps them and says which they are.
    @Test func ignoredEntriesAreFlaggedAndTheGitFolderIsHidden() async throws {
        let repo = "\(folder)/repo"
        try make(repo, folder: true)
        try git("init", "-q", "-b", "main", in: repo)
        try Data("build/\n*.log\n".utf8).write(to: URL(filePath: "\(repo)/.gitignore"))
        try make("\(repo)/src/main.swift")
        try make("\(repo)/build/out.o")
        try make("\(repo)/debug.log")
        try make("\(repo)/README.md")
        try make("\(repo)/.github", folder: true)
        try make("\(repo)/.DS_Store")

        #expect(await names(in: repo) == [".github", ".gitignore", "README.md", "build", "debug.log", "src"])
        #expect(await ignoredNames(in: repo) == ["build", "debug.log"])
        #expect(await reader.entries(of: repo).first { $0.name == "src" }?.isFolder == true)
        #expect(await ignoredNames(in: "\(repo)/src").isEmpty)
        #expect(await ignoredNames(in: "\(repo)/build") == ["out.o"])
    }

    @Test func aWorktreeHidesTheGitFileThatPointsAtItsRepository() async throws {
        let repo = "\(folder)/repo"
        try make(repo, folder: true)
        try git("init", "-q", "-b", "main", in: repo)
        try make("\(repo)/a.txt")
        try git("add", ".", in: repo)
        try git("commit", "-q", "-m", "first", in: repo)
        try git("worktree", "add", "-q", "-b", "feature", "\(folder)/feature", in: repo)

        #expect(await names(in: "\(folder)/feature") == ["a.txt"])
    }

    @Test func aFolderWithoutGitListsEverything() async throws {
        let plain = "\(folder)/plain"
        try make("\(plain)/node_modules/x.js")
        try make("\(plain)/build/out.o")
        try make("\(plain)/notes.txt")

        #expect(await names(in: plain) == ["build", "node_modules", "notes.txt"])
        #expect(await ignoredNames(in: plain).isEmpty)
    }

    @Test func anUnreadableFolderIsEmpty() async throws {
        let locked = "\(folder)/locked"
        try make("\(locked)/secret.txt")
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked) }

        #expect(await reader.entries(of: locked).isEmpty)
    }
}
