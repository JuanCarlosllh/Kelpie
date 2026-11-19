@testable import KelpieCore
import Testing

/// The panels below are what Claude Code 2.1.328 drew under its prompt, captured while a subagent ran in the background.
struct AgentPanelTests {
    private func screen(_ panel: String) -> String {
        """
        ⏺ Agent "Slow probe" is waiting on its own background work · 6s
        ────────────────────────────────────────────────────────────
        ❯ Message @general-purpose…
        ────────────────────────────────────────────────────────────
        \(panel)
        """
    }

    @Test func theMainAgentShownNeedsNoKey() {
        #expect(AgentPanel.keyToShowMain(on: screen("  ⏵⏵ auto mode on · 1 shell · ↓ to manage\n  ⏺ main\n  ◯ general-purpose  waiting on 1 shell")) == nil)
        #expect(AgentPanel.keyToShowMain(on: screen("  ⏵⏵ auto mode on")) == nil)
    }

    @Test func fromThePromptTheKeysGoDownToThePanel() {
        #expect(AgentPanel.keyToShowMain(on: screen("  esc to stop · ↓ to manage\n  ◯ main\n  ⏺ general-purpose  waiting on 1 shell")) == .down)
        #expect(AgentPanel.keyToShowMain(on: screen("  enter to view tasks\n  ◯ main\n  ⏺ general-purpose  waiting on 1 shell")) == .down)
    }

    @Test func aSelectedSubagentMovesUpAndTheSelectedMainRowIsOpened() {
        #expect(AgentPanel.keyToShowMain(on: screen("  ↑/↓ to select\n  ◯ main\n❯ ⏺ general-purpose  waiting on 1 shell")) == .up)
        #expect(AgentPanel.keyToShowMain(on: screen("  ↑/↓ to select · enter to view\n❯ ◯ main\n  ⏺ general-purpose  waiting on 1 shell")) == .enter)
    }

    @Test func aReplyThatOpensWithACircleIsNoRow() {
        #expect(AgentPanel.keyToShowMain(on: "⏺ main is the branch I will use\n❯ fix it") == nil)
    }

    @Test func arrowsKeepTheirLegacyCodesAndReturnFollowsTheKeyboardMode() {
        #expect(AgentTyping.key(.down, kittyFlags: 8) == Array("\u{1B}[B".utf8))
        #expect(AgentTyping.key(.enter, kittyFlags: 0) == [0x0D])
        #expect(AgentTyping.key(.enter, kittyFlags: 8) == Array("\u{1B}[13u".utf8))
    }
}
