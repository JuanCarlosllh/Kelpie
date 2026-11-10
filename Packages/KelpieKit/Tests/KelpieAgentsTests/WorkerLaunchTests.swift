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

    /// The prompt must not come back on resume, or a relaunch would start the task again.
    @Test func resumeKeepsTheFlagsAndDropsThePrompt() {
        let argv = ["claude", "--model", "opus", "--permission-mode", "plan", "--", "--resume fake"]

        #expect(ClaudeCode.options(from: argv) == ["--model", "opus", "--permission-mode", "plan"])
    }
}
