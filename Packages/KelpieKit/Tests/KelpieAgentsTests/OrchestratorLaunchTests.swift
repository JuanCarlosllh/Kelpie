import Foundation
@testable import KelpieAgents
@testable import KelpieCore
import Testing

struct OrchestratorLaunchTests {
    private let resources = "/Applications/Kelpie.app/Contents/Resources"
    private let plugin = "/Applications/Kelpie.app/Contents/Resources/kelpie-orchestrator-plugin"
    private let workflows = "/Users/me/Library/Application Support/Kelpie/orchestrator-release/.kelpie/workflows-plugin"

    private static let bundled = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Agents/\(ClaudeCode.orchestratorPluginFolder)")

    private var flags: [String] {
        [
            "--plugin-dir", plugin,
            "--plugin-dir", workflows,
            "--append-system-prompt-file", plugin + "/system-prompt.md",
            "--disallowedTools", "Edit,MultiEdit,Write,NotebookEdit",
        ]
    }

    @Test func theOrchestratorLoadsItsPluginItsWorkflowsAndPromptAndCannotEditFiles() {
        let command = ClaudeCode.orchestratorCommand(program: "claude", resources: resources, workflows: workflows)

        #expect(command == (["claude"] + flags).map(ShellWords.quoted).joined(separator: " "))
    }

    /// The user's `settings.local.json` may turn the sandbox on, and only command-line settings outrank it.
    @Test func anOrchestratorThatSkipsPermissionsAlsoLeavesTheSandboxAndKeepsBothOnResume() {
        let skipping = ["--dangerously-skip-permissions", "--settings", #"{"sandbox":{"enabled":false}}"#]

        let command = ClaudeCode.orchestratorCommand(program: "claude", resources: resources, workflows: workflows, skipsPermissions: true)
        let options = ClaudeCode.options(from: ["claude"] + skipping + flags)

        #expect(command == (["claude"] + skipping + flags).map(ShellWords.quoted).joined(separator: " "))
        #expect(options == skipping + flags)
    }

    @Test func anotherProgramStandsInForClaude() {
        let command = ClaudeCode.orchestratorCommand(program: "/tmp/fake claude", resources: resources, workflows: workflows)

        #expect(command.hasPrefix("'/tmp/fake claude' '--plugin-dir' "))
    }

    /// Resume repeats the reported flags, so a flag that the tables misread would lose the prompt, the plugin or the workflows.
    @Test func everyFlagOfTheOrchestratorSurvivesResume() {
        let options = ClaudeCode.options(from: ["claude"] + flags)
        let agent = SavedAgent(kind: ClaudeCode().kind, session: "abc-123", folder: "/o", options: options ?? [])

        #expect(options == flags)
        #expect(ClaudeCode().resumeCommand(agent) == (["claude"] + flags + ["--resume", "abc-123"]).map(ShellWords.quoted).joined(separator: " "))
    }

    /// A resumed session runs no wait, and an idle orchestrator would not start one until someone writes to it.
    @Test func aResumedOrchestratorIsToldToListenOutOfTheUsersSight() {
        let agent = SavedAgent(kind: ClaudeCode().kind, session: "abc-123", folder: "/o", options: flags)
        let prompt = OrchestratorResume.prompt

        let command = ClaudeCode().resumeCommand(agent, prompt: prompt)

        #expect(command == (["claude"] + flags + ["--resume", "abc-123", prompt]).map(ShellWords.quoted).joined(separator: " "))
        #expect(prompt.contains("kelpie wait"))
        #expect(Conversation.userText(prompt) == nil)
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
