import KelpieCore
@testable import KelpieUI
import Testing

struct TabIndicatorTests {
    private func tab(exitCode: UInt32? = nil, agent: AgentState? = nil, foreground: String? = nil, activity: Bool = false) -> TerminalTab {
        TerminalTab(id: TerminalID(rawValue: 1), title: "claude", exitCode: exitCode, hasActivity: activity, agent: agent, foreground: foreground)
    }

    /// A program that exited has no agent any more, an agent state says more than its process name, and both say more than an unseen bell.
    @Test(arguments: [
        (UInt32?.some(0), AgentState?.some(.running), String?.some("npm"), true, TabIndicator?.some(.exited(success: true))),
        (2, nil, nil, false, .exited(success: false)),
        (nil, .waiting, "claude", true, .agent(.waiting)),
        (nil, .done, nil, false, .agent(.done)),
        (nil, nil, "npm", true, .running("npm")),
        (nil, nil, nil, true, .activity),
        (nil, nil, nil, false, nil),
    ])
    func theIndicatorPrefersExitThenAgentThenRunningThenActivity(
        exitCode: UInt32?,
        agent: AgentState?,
        foreground: String?,
        activity: Bool,
        expected: TabIndicator?,
    ) {
        #expect(TabIndicator(tab(exitCode: exitCode, agent: agent, foreground: foreground, activity: activity)) == expected)
    }

    /// Unsaved edits are the one thing the user can lose, so the dot outranks an unseen change.
    @Test func anEditedFileShowsItsDotBeforeUnseenActivity() {
        let edited = TerminalTab(id: TabID(rawValue: 2), title: "main.swift", exitCode: nil, hasActivity: true, agent: nil, isEdited: true)

        #expect(TabIndicator(edited) == .edited)
    }

    @Test func everyStateHasASpokenName() {
        #expect(AgentState.allCases.map(\.spokenName) == ["Idle", "Done", "Running", "Waiting for input"])
    }
}
