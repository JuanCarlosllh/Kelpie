import KelpieCore
@testable import KelpieUI
import Testing

struct TabIndicatorTests {
    private func tab(exitCode: UInt32? = nil, agent: AgentState? = nil, activity: Bool = false) -> TerminalTab {
        TerminalTab(id: TerminalID(rawValue: 1), title: "claude", exitCode: exitCode, hasActivity: activity, agent: agent)
    }

    /// A program that exited has no agent any more, and an agent state says more than an unseen bell.
    @Test(arguments: [
        (UInt32?.some(0), AgentState?.some(.running), true, TabIndicator?.some(.exited(success: true))),
        (2, nil, false, .exited(success: false)),
        (nil, .waiting, true, .agent(.waiting)),
        (nil, .done, false, .agent(.done)),
        (nil, nil, true, .activity),
        (nil, nil, false, nil),
    ])
    func theIndicatorPrefersExitThenAgentThenActivity(exitCode: UInt32?, agent: AgentState?, activity: Bool, expected: TabIndicator?) {
        #expect(TabIndicator(tab(exitCode: exitCode, agent: agent, activity: activity)) == expected)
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
