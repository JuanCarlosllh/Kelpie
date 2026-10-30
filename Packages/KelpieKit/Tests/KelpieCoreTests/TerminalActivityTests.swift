@testable import KelpieCore
import Testing

struct TerminalActivityTests {
    private let one = TerminalID(rawValue: 1)
    private let two = TerminalID(rawValue: 2)
    private let three = TerminalID(rawValue: 3)

    private func scratchpad(_ terminals: TerminalID...) -> Workspace {
        var workspace = Workspace()
        for terminal in terminals {
            workspace.attach(terminal, to: .scratchpad)
        }
        return workspace
    }

    @Test func activityInAHiddenTabStaysUntilTheTabIsShown() throws {
        var workspace = scratchpad(one, two)
        var activity = TerminalActivity()

        activity.note(one, in: workspace)
        activity.forgetSeen(in: workspace)
        #expect(activity.terminals == [one])

        try workspace.selectTerminal(one)
        activity.forgetSeen(in: workspace)
        #expect(activity.terminals.isEmpty)
    }

    @Test func activityInATabOnScreenIsNotWorthADot() throws {
        var workspace = scratchpad(one, two)
        try workspace.split(nil, side: .right, with: one)
        var activity = TerminalActivity()

        activity.note(one, in: workspace)
        activity.note(two, in: workspace)

        #expect(activity.terminals.isEmpty)
    }

    @Test func aZoomedPaneHidesTheTabsOfTheOtherPanes() throws {
        var workspace = scratchpad(one, two)
        try workspace.split(nil, side: .right, with: two)
        try workspace.toggleZoom(nil)
        var activity = TerminalActivity()

        activity.note(one, in: workspace)

        #expect(activity.terminals == [one])
    }

    @Test func activityInAnotherSpaceStaysUntilThatSpaceIsSelected() throws {
        var workspace = Workspace()
        let project = workspace.add(folder: "/work/app")
        workspace.attach(one, to: .project(project))
        try workspace.select(.scratchpad)
        var activity = TerminalActivity()

        activity.note(one, in: workspace)
        activity.forgetSeen(in: workspace)
        #expect(activity.terminals == [one])

        try workspace.select(.project(project))
        activity.forgetSeen(in: workspace)
        #expect(activity.terminals.isEmpty)
    }

    @Test func closedAndUnknownTerminalsLeaveNoActivityBehind() {
        var workspace = scratchpad(one, two)
        var activity = TerminalActivity()

        activity.note(three, in: workspace)
        activity.note(one, in: workspace)
        workspace.detach(one)
        activity.forgetSeen(in: workspace)

        #expect(activity.terminals.isEmpty)
    }

    @Test func theOtherTabsOfATerminalAreOnlyThoseOfItsOwnPane() throws {
        var workspace = scratchpad(one, two, three)
        try workspace.split(nil, side: .right, with: three)

        #expect(workspace.otherTabs(of: one) == [two])
        #expect(workspace.otherTabs(of: three).isEmpty)
        #expect(workspace.otherTabs(of: TerminalID(rawValue: 9)).isEmpty)
    }
}
