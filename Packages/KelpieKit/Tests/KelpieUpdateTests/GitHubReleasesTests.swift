import Foundation
import KelpieCore
@testable import KelpieUpdate
import Testing

struct GitHubReleasesTests {
    private let current = SemanticVersion(major: 0, minor: 1, patch: 0)
    private let next = SemanticVersion(major: 0, minor: 2, patch: 0)

    private func installation(_ folder: URL, repository: String = "owner/kelpie-\(UUID().uuidString)") throws -> UpdateInstallation {
        let app = folder.appending(path: "installed/Kelpie.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        return UpdateInstallation(repository: repository, app: app, bundleID: "dev.kelpie.Kelpie", version: current)
    }

    private func download(_ name: String = UUID().uuidString) -> URL {
        URL(string: "https://github.test/download/\(name)/Kelpie-0.2.0-arm64.zip")!
    }

    @Test func aRepositoryWithoutReleasesOrNotPublicHasNoUpdate() async throws {
        let installation = try installation(FakeApp.folder())
        FakeGitHub.serve(FakeGitHub.latest(installation.repository), status: 404)
        #expect(try await FakeGitHub.releases(installation).latest(newerThan: current) == nil)
    }

    @Test(arguments: [(403, UpdateError.rateLimited), (429, .rateLimited), (500, .unreachable)])
    func aRefusalIsAnError(status: Int, error: UpdateError) async throws {
        let installation = try installation(FakeApp.folder())
        FakeGitHub.serve(FakeGitHub.latest(installation.repository), status: status)
        await #expect(throws: error) { try await FakeGitHub.releases(installation).latest(newerThan: current) }
    }

    @Test func theLatestReleaseOfTheRepositoryIsRead() async throws {
        let installation = try installation(FakeApp.folder())
        FakeGitHub.serve(FakeGitHub.latest(installation.repository), body: ReleaseReplyTests.reply(tag: "v0.2.0", asset: "Kelpie-0.2.0-arm64.zip"))
        let update = try await FakeGitHub.releases(installation).latest(newerThan: current)
        #expect(update?.version == next)
    }

    @Test func aStagedAppIsUnpackedNextToTheInstalledOneAndVerified() async throws {
        let folder = try FakeApp.folder()
        let zip = try FakeApp.zip(FakeApp.make(in: folder.appending(path: "built")))
        let url = download()
        FakeGitHub.serve(url, body: zip)
        let installation = try installation(folder)
        let staged = try await FakeGitHub.releases(installation).stage(
            AvailableUpdate(version: next, download: url, size: zip.count, sha256: FakeApp.sha256(zip)),
        )
        #expect(staged.version == next)
        #expect(FileManager.default.fileExists(atPath: staged.app.appending(path: "Contents/MacOS/Kelpie").path))
        #expect(!FileManager.default.fileExists(atPath: staged.app.deletingLastPathComponent().appending(path: "update.zip").path))
        let volume = { (url: URL) in try url.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier as? NSObject }
        #expect(try volume(staged.app) == volume(installation.app))
    }

    @Test func aRedirectToStorageIsFollowed() async throws {
        let folder = try FakeApp.folder()
        let zip = try FakeApp.zip(FakeApp.make(in: folder.appending(path: "built")))
        let url = download()
        let storage = try #require(URL(string: "https://storage.test/\(UUID().uuidString)"))
        FakeGitHub.serve(url, status: 302, redirect: storage)
        FakeGitHub.serve(storage, body: zip)
        let update = AvailableUpdate(version: next, download: url, size: zip.count, sha256: FakeApp.sha256(zip))
        let staged = try await FakeGitHub.releases(installation(folder)).stage(update)
        #expect(staged.version == next)
    }

    @Test func aRedirectToAnUntrustedHostIsRefused() async throws {
        let url = download()
        try FakeGitHub.serve(url, status: 302, redirect: #require(URL(string: "https://evil.test/Kelpie.zip")))
        try FakeGitHub.serve(#require(URL(string: "https://evil.test/Kelpie.zip")), body: Data("payload".utf8))
        let update = AvailableUpdate(version: next, download: url, size: 7, sha256: FakeApp.sha256(Data("payload".utf8)))
        await #expect(throws: UpdateError.untrustedHost("evil.test")) {
            try await FakeGitHub.releases(installation(FakeApp.folder())).stage(update)
        }
    }

    @Test func anUntrustedDownloadIsNeverAsked() async throws {
        let update = try AvailableUpdate(version: next, download: #require(URL(string: "https://evil.test/Kelpie.zip")), size: 1, sha256: "")
        await #expect(throws: UpdateError.untrustedHost("evil.test")) {
            try await FakeGitHub.releases(installation(FakeApp.folder())).stage(update)
        }
    }

    @Test func aDownloadMustHaveTheSizeAndHashGitHubGave() async throws {
        let body = Data("not the release".utf8)
        let url = download()
        FakeGitHub.serve(url, body: body)
        let releases = try FakeGitHub.releases(installation(FakeApp.folder()))
        await #expect(throws: UpdateError.sizeMismatch) {
            try await releases.stage(AvailableUpdate(version: next, download: url, size: body.count + 1, sha256: FakeApp.sha256(body)))
        }
        await #expect(throws: UpdateError.hashMismatch) {
            try await releases.stage(AvailableUpdate(version: next, download: url, size: body.count, sha256: FakeApp.sha256(Data())))
        }
        await #expect(throws: UpdateError.tooLarge) {
            try await releases.stage(AvailableUpdate(version: next, download: url, size: GitHubReleases.limit + 1, sha256: ""))
        }
    }

    @Test(arguments: [
        (id: "dev.kelpie.Kelpie.debug", version: "0.2.0", signed: true, reason: "it is not dev.kelpie.Kelpie"),
        (id: "dev.kelpie.Kelpie", version: "0.1.5", signed: true, reason: "it is not version 0.2.0"),
        (id: "dev.kelpie.Kelpie", version: "0.2.0", signed: false, reason: "its signature does not verify"),
    ])
    func aStagedAppMustBeTheReleaseItClaims(id: String, version: String, signed: Bool, reason: String) async throws {
        let folder = try FakeApp.folder()
        let zip = try FakeApp.zip(FakeApp.make(in: folder.appending(path: "built"), id: id, version: version, signed: signed))
        let url = download()
        FakeGitHub.serve(url, body: zip)
        let update = AvailableUpdate(version: next, download: url, size: zip.count, sha256: FakeApp.sha256(zip))
        await #expect(throws: UpdateError.wrongApp(reason)) { try await FakeGitHub.releases(installation(folder)).stage(update) }
    }
}
