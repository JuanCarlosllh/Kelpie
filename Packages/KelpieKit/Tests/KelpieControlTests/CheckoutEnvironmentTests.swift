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
            "KELPIE_EXTENSIONS": base + "-extensions",
            "KELPIE_ORCHESTRATOR": base + "-orchestrator",
            "KELPIE_WORKERS": base + "-workers.json",
            "KELPIE_CONVERSATION_IMAGES": base + "-conversation-images",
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

    @Test("Catches: run.sh and a Dock launch derive different files for one checkout, or smoke leaves a file on the user's copy")
    func runAndSmokeAgreeWithEveryFileOfACheckout() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let run = try String(contentsOf: root.appending(path: "scripts/run.sh"), encoding: .utf8)
        let smoke = try String(contentsOf: root.appending(path: "scripts/smoke.sh"), encoding: .utf8)
        let defaults = CheckoutEnvironment.defaults(bundle: bundle(in: "/work/kelpie"), home: home)
        let socket = try #require(defaults["KELPIE_SOCKET"])

        for (key, expected) in defaults where key != "KELPIE_SOCKET" {
            let match = try #require(run.firstMatch(of: Regex("\\$\\{\(key):-(\\$\\{socket%\\.sock\\}[^}\"]*)\\}")), "run.sh has no default for \(key)")
            let shell = Process()
            shell.executableURL = URL(fileURLWithPath: "/bin/bash")
            shell.arguments = ["-c", "printf %s \"\(String(match.output[1].substring ?? ""))\"", "--"]
            shell.environment = ["socket": socket]
            let output = Pipe()
            shell.standardOutput = output
            try shell.run()
            shell.waitUntilExit()

            #expect(String(bytes: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) == expected, "run.sh gives another \(key)")
            #expect(smoke.contains("export \(key)\n"), "smoke.sh does not export \(key)")
        }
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
