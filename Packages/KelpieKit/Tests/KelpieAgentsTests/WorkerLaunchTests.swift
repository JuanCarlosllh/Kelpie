import Foundation
@testable import KelpieAgents
import KelpieCore
import Testing

struct WorkerLaunchTests {
    @Test func theWorkerGetsItsPromptAsTheStartingPromptAfterItsFlags() {
        let agent = WorkerAgent(prompt: "- fix it, don't ask", model: "opus", mode: "plan")

        let command = ClaudeCode.workerCommand(program: "claude", agent: agent)

        #expect(command == #"'claude' '--model' 'opus' '--permission-mode' 'plan' '--' '- fix it, don'\''t ask'"#)
    }

    @Test func withoutAModelOrModeClaudeCodeKeepsTheUsersDefaults() {
        #expect(ClaudeCode.workerCommand(program: "/tmp/fake", agent: WorkerAgent(prompt: "go", model: nil, mode: nil)) == "'/tmp/fake' '--' 'go'")
    }

    @Test func theUsersSettingStartsTheWorkerSkippingPermissionsAndResumeKeepsIt() {
        let command = ClaudeCode.workerCommand(program: "claude", agent: WorkerAgent(prompt: "go", model: nil, mode: nil), skipsPermissions: true)

        #expect(command == "'claude' '--dangerously-skip-permissions' '--' 'go'")
        #expect(ClaudeCode.options(from: ["claude", "--dangerously-skip-permissions", "--", "go"]) == ["--dangerously-skip-permissions"])
    }

    /// A worker that ends its turn asking for a go-ahead in prose reads as done, and nothing moves it on.
    @Test func aWorkerLearnsItHasAnOrchestratorAndResumeKeepsIt() throws {
        let agent = WorkerAgent(prompt: "go", model: nil, mode: nil)
        let file = "/K.app/Contents/Resources/\(ClaudeCode.orchestratorPluginFolder)/\(ClaudeCode.workerPromptFile)"

        let command = ClaudeCode.workerCommand(program: "claude", agent: agent, resources: "/K.app/Contents/Resources")

        #expect(command == "'claude' '--append-system-prompt-file' '\(file)' '--' 'go'")
        #expect(ClaudeCode.options(from: ["claude", "--append-system-prompt-file", file, "--", "go"]) == ["--append-system-prompt-file", file])
        let prompt = try String(contentsOf: Self.bundled.appending(path: ClaudeCode.workerPromptFile), encoding: .utf8)
        #expect(prompt.contains("AskUserQuestion"))
        #expect(!prompt.contains("kelpie "))
    }

    private static let bundled = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Agents/\(ClaudeCode.orchestratorPluginFolder)")

    /// The prompt must not come back on resume, or a relaunch would start the task again.
    @Test func resumeKeepsTheFlagsAndDropsThePrompt() {
        let argv = ["claude", "--model", "opus", "--permission-mode", "plan", "--", "--resume fake"]

        #expect(ClaudeCode.options(from: argv) == ["--model", "opus", "--permission-mode", "plan"])
    }
}
