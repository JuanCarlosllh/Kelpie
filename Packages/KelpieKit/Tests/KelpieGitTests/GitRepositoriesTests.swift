import Foundation
import KelpieCore
@testable import KelpieGit
import Testing

struct GitRepositoriesTests {
    private let fixture: GitFixture
    private let repositories: GitRepositories

    init() throws {
        fixture = try GitFixture()
        let environment = ProcessInfo.processInfo.environment.merging(GitFixture.isolated) { _, new in new }
        repositories = GitRepositories { environment }
    }

    @Test func aCloneLandsInItsFolderWithTheURLAsItsOrigin() async throws {
        let source = try fixture.repository()
        let url = "file://\(source)"
        let path = "\(fixture.folder)/projects/app"

        try await repositories.clone(url, to: path)

        #expect(FileManager.default.fileExists(atPath: path + "/a.txt"))
        #expect(await repositories.remote(of: path) == url)
    }

    @Test func aFolderWithoutAnOriginHasNoRemote() async throws {
        let source = try fixture.repository()

        #expect(await repositories.remote(of: source) == nil)
        #expect(await repositories.remote(of: fixture.folder + "/missing") == nil)
    }

    @Test func aRepositoryThatDoesNotExistFailsTheClone() async {
        await #expect(throws: CloneError.gitFailed) {
            try await repositories.clone("file://\(fixture.folder)/nothing", to: "\(fixture.folder)/projects/nothing")
        }
    }

    /// `ext::` runs a command, and a leading dash would be read as an option.
    @Test(arguments: ["ext::sh -c touch% /tmp/x", "-uhttps://evil", "/abs/folder"])
    func aURLGitCouldMisreadIsNeverRun(url: String) async {
        await #expect(throws: CloneError.invalidURL) {
            try await repositories.clone(url, to: "\(fixture.folder)/projects/x")
        }
    }
}
