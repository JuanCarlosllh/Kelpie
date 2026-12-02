import Foundation
import KelpieCore
@testable import KelpieUpdate
import Testing

struct UpdateInstallationTests {
    private func bundle(repository: String?, version: String = "0.4.1") throws -> Bundle {
        let app = try FakeApp.folder().appending(path: "Kelpie.app")
        try FileManager.default.createDirectory(at: app.appending(path: "Contents"), withIntermediateDirectories: true)
        var info: [String: Any] = ["CFBundleIdentifier": "dev.kelpie.Kelpie", "CFBundleShortVersionString": version, "CFBundlePackageType": "APPL"]
        info[UpdateInstallation.repositoryKey] = repository
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: app.appending(path: "Contents/Info.plist"))
        return try #require(Bundle(url: app))
    }

    @Test func aReleaseBuildNamesItsRepositoryAndVersion() throws {
        let installation = try UpdateInstallation.current(bundle(repository: "JuanCarlosllh/Kelpie")).get()
        #expect(installation.repository == "JuanCarlosllh/Kelpie")
        #expect(installation.version == SemanticVersion(major: 0, minor: 4, patch: 1))
        #expect(installation.bundleID == "dev.kelpie.Kelpie")
    }

    @Test(arguments: [nil, ""])
    func aBuildFromSourceNeverUpdates(repository: String?) throws {
        let result = try UpdateInstallation.current(bundle(repository: repository))
        #expect(throws: UpdateError.unavailable("this build was not made by the release workflow")) { try result.get() }
    }

    @Test func anAppWithoutAReleaseVersionNeverUpdates() throws {
        let result = try UpdateInstallation.current(bundle(repository: "o/k", version: "0.1"))
        #expect(throws: UpdateError.unavailable("the app has no bundle id or version")) { try result.get() }
    }

    @Test(arguments: ["owner/repo", "my-org/kelpie.app", "a_b/c-d"])
    func aRepositoryIsOwnerSlashName(text: String) {
        #expect(UpdateInstallation.isRepository(text))
    }

    @Test(arguments: ["owner", "owner/repo/extra", "/repo", "owner/", "../repo", "owner/..", "own er/repo", "owner/repo?x=1", "ówner/repo"])
    func anythingElseIsNoRepository(text: String) {
        #expect(!UpdateInstallation.isRepository(text))
    }
}
