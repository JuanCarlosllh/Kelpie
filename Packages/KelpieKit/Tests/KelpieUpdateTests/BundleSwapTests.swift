import Foundation
import KelpieCore
@testable import KelpieUpdate
import Testing

struct BundleSwapTests {
    private func installed(in folder: URL) throws -> (app: URL, staged: URL) {
        let app = folder.appending(path: "Applications/Kelpie.app")
        let staged = folder.appending(path: "staging/Kelpie.app")
        for (bundle, marker) in [(app, "old"), (staged, "new")] {
            try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
            try Data(marker.utf8).write(to: bundle.appending(path: "marker"))
        }
        return (app, staged)
    }

    private func marker(_ app: URL) throws -> String {
        try String(contentsOf: app.appending(path: "marker"), encoding: .utf8)
    }

    @Test func theStagedAppTakesThePlaceOfTheInstalledOne() throws {
        let (app, staged) = try installed(in: FakeApp.folder())
        let swap = BundleSwap(app: app, staged: staged)
        try swap.run()
        #expect(try marker(app) == "new")
        #expect(try marker(staged.deletingLastPathComponent().appending(path: "previous-Kelpie.app")) == "old")
        swap.cleanUp()
        #expect(!FileManager.default.fileExists(atPath: staged.deletingLastPathComponent().path))
        #expect(try marker(app) == "new")
    }

    @Test func theOldAppStaysWhenTheNewOneIsMissing() throws {
        let (app, staged) = try installed(in: FakeApp.folder())
        try FileManager.default.removeItem(at: staged)
        #expect(throws: UpdateError.cannotInstall("the new app could not be moved into place")) { try BundleSwap(app: app, staged: staged).run() }
        #expect(try marker(app) == "old")
    }

    /// A rename keeps the inode, so a session host that runs the old files keeps reading them.
    @Test func anOpenFileOfTheOldAppStaysReadable() throws {
        let (app, staged) = try installed(in: FakeApp.folder())
        let handle = try FileHandle(forReadingFrom: app.appending(path: "marker"))
        try BundleSwap(app: app, staged: staged).run()
        BundleSwap(app: app, staged: staged).cleanUp()
        #expect(try handle.readToEnd() == Data("old".utf8))
    }

    @Test func theWaitEndsWhenTheProcessQuitsAndNotBefore() throws {
        let sleeper = Process()
        sleeper.executableURL = URL(fileURLWithPath: "/bin/sleep")
        sleeper.arguments = ["30"]
        try sleeper.run()
        #expect(!BundleSwap.waitForExit(of: sleeper.processIdentifier, timeout: .milliseconds(300)))
        sleeper.terminate()
        sleeper.waitUntilExit()
        #expect(BundleSwap.waitForExit(of: sleeper.processIdentifier, timeout: .seconds(5)))
    }

    @Test func theNewAppOpensBehindWithTheVariablesOfItsCopy() {
        let app = URL(fileURLWithPath: "/Applications/Kelpie.app")
        let environment = ["KELPIE_SOCKET": "/tmp/s.sock", "HOME": "/Users/me", "KELPIE_LAYOUT": "/tmp/l.json"]
        #expect(BundleSwap.openArguments(app: app, background: true, environment: environment) == [
            "-g", "--env", "KELPIE_LAYOUT=/tmp/l.json", "--env", "KELPIE_SOCKET=/tmp/s.sock", "/Applications/Kelpie.app",
        ])
        #expect(BundleSwap.openArguments(app: app, background: false, environment: [:]) == ["/Applications/Kelpie.app"])
    }
}
