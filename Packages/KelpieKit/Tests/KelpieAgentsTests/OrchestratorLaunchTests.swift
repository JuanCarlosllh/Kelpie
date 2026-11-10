import Foundation
@testable import KelpieAgents
import KelpieCore
import Testing

struct OrchestratorLaunchTests {
    private let resources = "/Applications/Kelpie.app/Contents/Resources"
    private let plugin = "/Applications/Kelpie.app/Contents/Resources/kelpie-orchestrator-plugin"

    private static let bundled = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Agents/\(ClaudeCode.orchestratorPluginFolder)")

    private var flags: [String] {
        [
            "--plugin-dir", plugin,
            "--append-system-prompt-file", plugin + "/system-prompt.md",
            "--disallowedTools", "Edit,MultiEdit,Write,NotebookEdit",
        ]
    }

    @Test func theOrchestratorLoadsItsPluginAndPromptAndCannotEditFiles() {
        let command = ClaudeCode.orchestratorCommand(program: "claude", resources: resources)

        #expect(command == (["claude"] + flags).map(ShellWords.quoted).joined(separator: " "))
    }

    @Test func anotherProgramStandsInForClaude() {
        let command = ClaudeCode.orchestratorCommand(program: "/tmp/fake claude", resources: resources)

        #expect(command.hasPrefix("'/tmp/fake claude' '--plugin-dir' "))
    }

    /// Resume repeats the reported flags, so a flag that the tables misread would lose the prompt or the plugin.
    @Test func everyFlagOfTheOrchestratorSurvivesResume() {
        let options = ClaudeCode.options(from: ["claude"] + flags)
        let agent = SavedAgent(kind: ClaudeCode().kind, session: "abc-123", folder: "/o", options: options ?? [])

        #expect(options == flags)
        #expect(ClaudeCode().resumeCommand(agent) == (["claude"] + flags + ["--resume", "abc-123"]).map(ShellWords.quoted).joined(separator: " "))
    }

    @Test func theBundledPluginHoldsThePromptAndTheCommandsSkillButNoHooks() throws {
        let manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.bundled.appending(path: ".claude-plugin/plugin.json"))) as? [String: Any]
        let prompt = try String(contentsOf: Self.bundled.appending(path: ClaudeCode.orchestratorPromptFile), encoding: .utf8)
        let skill = try String(contentsOf: Self.bundled.appending(path: "skills/kelpie/SKILL.md"), encoding: .utf8)

        #expect(manifest?["name"] as? String == "kelpie-orchestrator")
        #expect(prompt.contains("never edit"))
        #expect(skill.hasPrefix("---\nname: kelpie\ndescription: "))
        #expect(!FileManager.default.fileExists(atPath: Self.bundled.appending(path: "hooks").path))
    }
}
