@testable import KelpieCore
import Testing

struct WorkspaceOrchestratorTests {
    private let one = TerminalID(rawValue: 1)
    private let two = TerminalID(rawValue: 2)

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
        workspace.attach(one, to: .orchestrator)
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
        workspace.attach(orchestrator, to: .orchestrator)

        let layout = workspace.layout { _ in TerminalDetails(folder: "/o", title: "claude", hasExited: false) }
        let restored = Workspace(saved: workspace.saved, layout: layout)

        #expect(layout.spaces.map(\.kind) == [.orchestrator, .scratchpad])
        #expect(restored.terminals(in: .orchestrator) == [orchestrator])
        #expect(restored.terminals(in: .scratchpad) == [scratch])
        #expect(restored.session(of: orchestrator) == orchestratorSession)
        #expect(restored.session(of: scratch) == scratchSession)
    }
}
