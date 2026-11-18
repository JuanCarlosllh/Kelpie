@testable import KelpieCore
import Testing

struct WorkspaceOrchestratorTests {
    private let one = TerminalID(rawValue: 1)
    private let two = TerminalID(rawValue: 2)
    private let three = TerminalID(rawValue: 3)
    private let four = TerminalID(rawValue: 4)

    @Test func theOrchestratorIsAlwaysThereAndBelongsToNoProject() throws {
        var workspace = Workspace()
        workspace.add(folder: "/a")

        try workspace.select(.orchestrator)

        #expect(workspace.contains(.orchestrator))
        #expect(workspace.selected == .orchestrator)
        #expect(workspace.project(of: .orchestrator) == nil)
        #expect(workspace.worktree(of: .orchestrator) == nil)
        #expect(workspace.reviewRoot(of: .orchestrator) == nil)
    }

    @Test func theOrchestratorStartsInItsOwnFolderOnceTheWindowNamesIt() {
        var workspace = Workspace()
        #expect(workspace.startFolder(of: .orchestrator, home: "/Users/me") == "/Users/me")

        workspace.orchestratorFolder = "/Users/me/orchestrator"

        #expect(workspace.startFolder(of: .orchestrator, home: "/Users/me") == "/Users/me/orchestrator")
        #expect(workspace.startFolder(of: .scratchpad, home: "/Users/me") == "/Users/me")
    }

    @Test func theSelectionOfTheOrchestratorIsSavedAndAnotherSelectionClearsIt() throws {
        var workspace = Workspace()
        let id = workspace.add(folder: "/a")
        try workspace.select(.orchestrator)

        #expect(Workspace(saved: workspace.saved).selected == .orchestrator)
        try workspace.select(.project(id))
        #expect(Workspace(saved: workspace.saved).selected == .project(id))
        try workspace.select(.scratchpad)
        #expect(Workspace(saved: workspace.saved).selected == .scratchpad)
    }

    @Test func aProjectCommandWithoutAProjectNamesTheOrchestrator() throws {
        var workspace = Workspace()
        try workspace.select(.orchestrator)

        #expect(throws: CommandError.invalidArguments("the Orchestrator is selected, so pass project=N")) {
            try workspace.targetProject(nil)
        }
    }

    @Test func selectingATerminalOfTheOrchestratorSelectsTheOrchestrator() throws {
        var workspace = Workspace()
        workspace.attachOrchestrator(one)
        workspace.attach(two, to: .scratchpad)
        try workspace.select(.scratchpad)

        try workspace.selectTerminal(one)

        #expect(workspace.selected == .orchestrator)
        #expect(workspace.space(of: one) == .orchestrator)
    }

    @Test func removingAProjectKeepsTheOrchestratorSelected() throws {
        var workspace = Workspace()
        let id = workspace.add(folder: "/a")
        try workspace.select(.orchestrator)

        _ = try workspace.remove(id)

        #expect(workspace.selected == .orchestrator)
    }

    @Test func theOrchestratorLayoutSurvivesARelaunchAheadOfTheScratchpad() {
        var workspace = Workspace()
        let (orchestrator, orchestratorSession) = workspace.newTerminal()
        let (scratch, scratchSession) = workspace.newTerminal()
        workspace.attach(scratch, to: .scratchpad)
        workspace.attachOrchestrator(orchestrator)

        let layout = workspace.layout { _ in TerminalDetails(folder: "/o", title: "claude", hasExited: false) }
        let restored = Workspace(saved: workspace.saved, layout: layout)

        #expect(layout.spaces.map(\.kind) == [.orchestrator, .scratchpad])
        #expect(restored.terminals(in: .orchestrator) == [orchestrator])
        #expect(restored.terminals(in: .scratchpad) == [scratch])
        #expect(restored.session(of: orchestrator) == orchestratorSession)
        #expect(restored.session(of: scratch) == scratchSession)
    }

    /// The orchestrator's space shows only its terminal, so anything else opened there lands in the Scratchpad.
    @Test func aTabOpenedInTheOrchestratorsSpaceLandsInTheScratchpad() throws {
        var workspace = Workspace()
        workspace.attachOrchestrator(one)
        try workspace.select(.orchestrator)
        let pane = try #require(workspace.layout(of: .orchestrator).pane(of: one)?.id)

        workspace.attach(two, to: .orchestrator)
        try workspace.open(three, in: pane)
        try workspace.split(pane, side: .right, with: four)

        #expect(workspace.terminals(in: .orchestrator) == [one])
        #expect(workspace.terminals(in: .scratchpad) == [two, three, four])
        #expect(workspace.host(.orchestrator) == .scratchpad)
        #expect(workspace.host(.scratchpad) == .scratchpad)
    }

    @Test func noTabMovesIntoOrOutOfTheOrchestratorsSpace() throws {
        var workspace = Workspace()
        workspace.attachOrchestrator(one)
        workspace.attach(two, to: .scratchpad)
        let orchestratorPane = try #require(workspace.layout(of: .orchestrator).pane(of: one)?.id)
        let scratchPane = try #require(workspace.layout(of: .scratchpad).pane(of: two)?.id)

        #expect(throws: CommandError.self) { try workspace.move(two, to: orchestratorPane, index: nil) }
        #expect(throws: CommandError.self) { try workspace.move(one, to: scratchPane, index: nil) }
        #expect(throws: CommandError.self) { try workspace.split(orchestratorPane, side: .right, with: one) }
    }

    /// Layouts saved before the rule may hold shells beside the orchestrator. They move to the Scratchpad and keep running.
    @Test func extraTabsOfAnOldLayoutMoveToTheScratchpad() {
        var workspace = Workspace()
        workspace.attachOrchestrator(one)
        workspace.attachOrchestrator(two)
        workspace.attachOrchestrator(three)

        workspace.keepOnlyOrchestrator(two)

        #expect(workspace.terminals(in: .orchestrator) == [two])
        #expect(workspace.terminals(in: .scratchpad) == [one, three])
    }
}
