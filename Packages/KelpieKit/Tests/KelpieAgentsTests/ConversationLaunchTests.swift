@testable import KelpieAgents
import KelpieCore
import Testing

/// New Claude Code Conversation starts plain `claude` that reads Kelpie's pasted images without asking.
struct ConversationLaunchTests {
    private let images = "/Users/me/Library/Application Support/Kelpie/conversation-images-release"

    @Test func aNewConversationReadsKelpiesImagesFolder() {
        let command = ClaudeCode.conversationCommand(program: "claude", images: images)

        #expect(command == ["claude", "--add-dir", images].map(ShellWords.quoted).joined(separator: " "))
    }

    @Test func skippingPermissionsAlsoLeavesTheSandboxAsTheOrchestratorDoes() {
        let command = ClaudeCode.conversationCommand(program: "claude", images: images, skipsPermissions: true)

        let words = ["claude", "--dangerously-skip-permissions", "--settings", #"{"sandbox":{"enabled":false}}"#, "--add-dir", images]
        #expect(command == words.map(ShellWords.quoted).joined(separator: " "))
    }

    @Test func aResumeKeepsTheImagesFolderAndTheSkippedPermissions() {
        let flags = ["--dangerously-skip-permissions", "--settings", #"{"sandbox":{"enabled":false}}"#, "--add-dir", images]
        let options = ClaudeCode.options(from: ["claude"] + flags)
        let agent = SavedAgent(kind: .claude, session: "abc-123", folder: "/w", options: options ?? [])

        #expect(options == flags)
        #expect(ClaudeCode().resumeCommand(agent) == (["claude"] + flags + ["--resume", "abc-123"]).map(ShellWords.quoted).joined(separator: " "))
    }
}
