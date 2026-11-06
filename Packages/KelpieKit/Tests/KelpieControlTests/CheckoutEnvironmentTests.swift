import Foundation
@testable import KelpieControl
import Testing

struct CheckoutEnvironmentTests {
    private let home = "/Users/someone"

    private func bundle(in root: String) -> URL {
        URL(fileURLWithPath: root + CheckoutEnvironment.bundleSuffix)
    }

    @Test func aDebugBundleInACheckoutGetsTheFilesThatRunPassesForThatCheckout() {
        let base = "/Users/someone/Library/Application Support/Kelpie/debug-68b758a9"

        #expect(CheckoutEnvironment.defaults(bundle: bundle(in: "/work/kelpie"), home: home) == [
            "KELPIE_SOCKET": base + ".sock",
            "KELPIE_SESSIONS": base,
            "KELPIE_LAYOUT": base + "-layout.json",
            "KELPIE_PROJECTS": base + "-projects.json",
            "KELPIE_SETTINGS": base + "-settings.json",
            "KELPIE_THEMES": base + "-themes",
        ])
    }

    /// bin/kelpie finds the socket through the script, so a launch from the Dock must land on the same path.
    @Test func theSocketMatchesTheScriptOfThisCheckout() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let script = Process()
        script.executableURL = root.appendingPathComponent("scripts/socket-path.sh")
        script.environment = ["HOME": home, "PATH": "/usr/bin:/bin"]
        let output = Pipe()
        script.standardOutput = output
        try script.run()
        script.waitUntilExit()
        let printed = try #require(String(bytes: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8))

        #expect(script.terminationStatus == 0)
        #expect(CheckoutEnvironment.defaults(bundle: bundle(in: root.path), home: home)["KELPIE_SOCKET"] == printed.trimmingCharacters(in: .newlines))
    }

    @Test(arguments: ["/Applications/Kelpie.app", "/work/kelpie/build/Release/Kelpie.app"])
    func aBundleOutsideACheckoutKeepsTheDefaultFiles(path: String) {
        #expect(CheckoutEnvironment.defaults(bundle: URL(fileURLWithPath: path), home: home).isEmpty)
    }

    @Test func aGivenValueWinsButAnEmptyOneDoesNot() {
        let merged = CheckoutEnvironment.merged(
            ["KELPIE_SOCKET": "/tmp/k.sock", "KELPIE_LAYOUT": "", "HOME": home],
            defaults: ["KELPIE_SOCKET": "/d.sock", "KELPIE_LAYOUT": "/d-layout.json"],
        )

        #expect(merged == ["KELPIE_SOCKET": "/tmp/k.sock", "KELPIE_LAYOUT": "/d-layout.json", "HOME": home])
    }
}
