import Foundation
import KelpieCore
@testable import KelpieTerminal
import Testing

struct LoginEnvironmentTests {
    private static func zsh(zshrc: String) throws -> [String: String] {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kelpie-zdot-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try zshrc.write(to: folder.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
        return ["HOME": folder.path, "ZDOTDIR": folder.path, "PATH": "/usr/bin:/bin"]
    }

    @Test func interactiveShellConfigReachesTerminalsSoAgentCLIsAreOnPath() async throws {
        let environment = try Self.zsh(zshrc: "echo Welcome back\nexport KELPIE_PROBE=1\nexport PATH=/opt/agents/bin:$PATH\n")

        let login = try #require(await LoginEnvironment.resolve(shell: "/bin/zsh", environment: environment))

        #expect(login["KELPIE_PROBE"] == "1")
        #expect(login["PATH"]?.hasPrefix("/opt/agents/bin:") == true)
    }

    @Test func aSlowShellIsAbandonedSoTerminalsStillOpen() async throws {
        let environment = try Self.zsh(zshrc: "sleep 5\n")
        let started = ContinuousClock.now

        let login = await LoginEnvironment.resolve(shell: "/bin/zsh", environment: environment, timeout: .milliseconds(500))

        #expect(login == nil)
        #expect(started.duration(to: .now) < .seconds(1))
    }

    @Test func aMissingShellGivesNothing() async {
        #expect(await LoginEnvironment.resolve(shell: "/no/such/shell", environment: [:]) == nil)
    }

    @Test func launchValuesWinAndShellStateIsDropped() {
        let login = ["PATH": "/login", "FOO": "login", "PWD": "/somewhere", "TERM": "dumb", "SHLVL": "2"]

        let child = LoginEnvironment.childEnvironment(login: login, launch: ["FOO": "launch"])

        let blanked = [
            "KELPIE_SOCKET",
            "KELPIE_PROJECTS",
            "KELPIE_WORKSPACES",
            "KELPIE_SESSIONS",
            "KELPIE_LAYOUT",
            "KELPIE_SETTINGS",
            "KELPIE_THEMES",
            "KELPIE_EXTENSIONS",
            "KELPIE_BROWSER_STORE",
            "KELPIE_ORCHESTRATOR",
            "KELPIE_CLAUDE",
            "KELPIE_WORKERS",
            "KELPIE_WORKFLOWS",
            "KELPIE_CONVERSATION_IMAGES",
            "KELPIE_CLAUDE_CONFIG",
        ]
        .map { (
            $0,
            "",
        ) }
        #expect(child == ["PATH": "/login", "FOO": "launch"].merging(blanked) { first, _ in first })
    }

    @Test func childrenNeverInheritTheHostSocketSoTheyCannotQuitTheirOwnApp() {
        let child = LoginEnvironment.childEnvironment(login: nil, launch: ["KELPIE_SOCKET": "/tmp/host.sock"])

        #expect(child["KELPIE_SOCKET"] == "")
    }

    /// Only the orchestrator's terminals reach Kelpie, through their own socket and the bundled `kelpie` first on the PATH.
    @Test func theOrchestratorsTerminalsGetTheirSocketAndTheKelpieTool() {
        let access = OrchestratorAccess(socket: "/tmp/k-orchestrator.sock", tools: "/Apps/Kelpie.app/Contents/Helpers")

        let child = LoginEnvironment.childEnvironment(login: ["PATH": "/usr/bin:/bin"], launch: [:], orchestrator: access)

        #expect(child["KELPIE_SOCKET"] == "/tmp/k-orchestrator.sock")
        #expect(child["PATH"] == "/Apps/Kelpie.app/Contents/Helpers:/usr/bin:/bin")
        #expect(child["KELPIE_ORCHESTRATOR"] == "")
    }

    @Test func childrenNeverInheritTheHostProjectListSoANestedRunCannotRewriteIt() {
        let child = LoginEnvironment.childEnvironment(login: ["KELPIE_PROJECTS": "/tmp/host.json"], launch: [:])

        #expect(child["KELPIE_PROJECTS"] == "")
    }

    @Test func childrenNeverInheritTheHostBrowserStoreSoANestedRunCannotShareItsCookies() {
        let child = LoginEnvironment.childEnvironment(login: ["KELPIE_BROWSER_STORE": "6B656C70-6965-4000-8000-736D6F6B6501"], launch: [:])

        #expect(child["KELPIE_BROWSER_STORE"] == "")
    }

    @Test func childrenNeverInheritTheHostSettingsSoANestedRunCannotRewriteThem() {
        let child = LoginEnvironment.childEnvironment(login: ["KELPIE_SETTINGS": "/tmp/host-settings.json"], launch: [:])

        #expect(child["KELPIE_SETTINGS"] == "")
    }

    @Test func childrenNeverInheritTheHostExtensionsSoANestedRunCannotRemoveThem() {
        let child = LoginEnvironment.childEnvironment(login: ["KELPIE_EXTENSIONS": "/tmp/host-extensions"], launch: [:])

        #expect(child["KELPIE_EXTENSIONS"] == "")
    }

    @Test func childrenNeverInheritATemporaryWorkspacesFolderFromSmoke() {
        let child = LoginEnvironment.childEnvironment(login: ["KELPIE_WORKSPACES": "/tmp/smoke/workspaces"], launch: [:])

        #expect(child["KELPIE_WORKSPACES"] == "")
    }

    @Test func theUserShellComesFromTheAccountDatabase() {
        #expect(FileManager.default.isExecutableFile(atPath: LoginEnvironment.userShell))
    }
}
