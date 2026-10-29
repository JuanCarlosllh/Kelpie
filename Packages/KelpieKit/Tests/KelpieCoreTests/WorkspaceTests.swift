@testable import KelpieCore
import Testing

struct WorkspaceTests {
    private let one = TerminalID(rawValue: 1)
    private let two = TerminalID(rawValue: 2)
    private let three = TerminalID(rawValue: 3)

    @Test func addingAKnownFolderSelectsTheExistingProjectInsteadOfADuplicate() {
        var workspace = Workspace()
        let first = workspace.add(folder: "/work/kelpie")
        workspace.add(folder: "/work/other")

        #expect(workspace.add(folder: "/work/kelpie") == first)
        #expect(workspace.projects.count == 2)
        #expect(workspace.selected == .project(first))
    }

    @Test func removedIDsAreNeverReusedSoAStaleProjectArgumentCannotHitANewProject() throws {
        var workspace = Workspace()
        workspace.add(folder: "/a")
        let second = workspace.add(folder: "/b")
        _ = try workspace.remove(second)

        #expect(workspace.add(folder: "/c") == ProjectID(rawValue: 3))
    }

    @Test func theNameIsTheFolderName() {
        var workspace = Workspace()
        workspace.add(folder: "/Users/me/Kelpie")
        workspace.add(folder: "/")

        #expect(workspace.projects.map(\.name) == ["Kelpie", "/"])
    }

    @Test func removeWithoutAnIDRemovesTheSelectedProjectAndNeverTheScratchpad() throws {
        var workspace = Workspace()
        let id = workspace.add(folder: "/a")

        _ = try workspace.remove(nil)

        #expect(workspace.project(id) == nil)
        #expect(throws: CommandError.invalidArguments("the Scratchpad is selected, so pass project=N")) { try workspace.remove(nil) }
    }

    @Test func removingAnotherProjectKeepsTheSelection() throws {
        var workspace = Workspace()
        let other = workspace.add(folder: "/a")
        let selected = workspace.add(folder: "/b")

        _ = try workspace.remove(other)

        #expect(workspace.selected == .project(selected))
    }

    @Test func removingTheSelectedProjectFallsBackToTheScratchpadAndHandsBackItsTerminals() throws {
        var workspace = Workspace()
        let id = workspace.add(folder: "/a")
        workspace.attach(one, to: .project(id))
        workspace.attach(two, to: .scratchpad)
        workspace.attach(three, to: .project(id))

        #expect(try workspace.remove(id) == [one, three])
        #expect(workspace.selected == .scratchpad)
        #expect(!workspace.contains(.project(id)))
        #expect(workspace.terminals(in: .scratchpad) == [two])
    }

    @Test func unknownProjectsAreRejected() {
        var workspace = Workspace()
        #expect(throws: CommandError.invalidArguments("no project 9")) { try workspace.remove(ProjectID(rawValue: 9)) }
        #expect(throws: CommandError.invalidArguments("no project 9")) { try workspace.select(.project(ProjectID(rawValue: 9))) }
    }

    @Test func aSavedSelectionOfAMissingProjectOpensTheScratchpad() {
        let saved = SavedWorkspace(lastProjectID: 4, projects: [], selectedProject: ProjectID(rawValue: 4))

        #expect(Workspace(saved: saved).selected == .scratchpad)
    }

    @Test func terminalsStartInTheHomeFolderOrTheProjectFolder() {
        var workspace = Workspace()
        let id = workspace.add(folder: "/work/kelpie")

        #expect(workspace.startFolder(of: .scratchpad, home: "/Users/me") == "/Users/me")
        #expect(workspace.startFolder(of: .project(id), home: "/Users/me") == "/work/kelpie")
    }

    @Test func aTerminalOpensAsTheSelectedTabOfItsSpaceWithoutSwitchingSpaces() throws {
        var workspace = Workspace()
        let id = workspace.add(folder: "/a")
        try workspace.select(.scratchpad)

        workspace.attach(one, to: .project(id))
        workspace.attach(two, to: .project(id))

        #expect(workspace.selected == .scratchpad)
        #expect(workspace.terminals(in: .project(id)) == [one, two])
        #expect(workspace.selectedTerminal(in: .project(id)) == two)
        #expect(workspace.focusedTerminal == nil)
    }

    @Test func closingTheSelectedTabSelectsTheRightNeighbourThenTheLeftThenNothing() {
        var workspace = Workspace()
        for id in [one, two, three] {
            workspace.attach(id, to: .scratchpad)
        }
        try? workspace.selectTerminal(two)

        workspace.detach(two)
        #expect(workspace.focusedTerminal == three)
        workspace.detach(three)
        #expect(workspace.focusedTerminal == one)
        workspace.detach(one)
        #expect(workspace.focusedTerminal == nil)
        #expect(workspace.terminals(in: .scratchpad).isEmpty)
    }

    @Test func closingAnotherTabKeepsTheSelectedOne() {
        var workspace = Workspace()
        workspace.attach(one, to: .scratchpad)
        workspace.attach(two, to: .scratchpad)

        workspace.detach(one)

        #expect(workspace.focusedTerminal == two)
    }

    @Test func selectingATerminalAlsoSelectsItsSpace() throws {
        var workspace = Workspace()
        let id = workspace.add(folder: "/a")
        workspace.attach(one, to: .project(id))
        workspace.attach(two, to: .project(id))
        workspace.attach(three, to: .scratchpad)
        try workspace.select(.scratchpad)

        try workspace.selectTerminal(one)

        #expect(workspace.selected == .project(id))
        #expect(workspace.focusedTerminal == one)
        #expect(throws: TerminalError.unknown(TerminalID(rawValue: 9))) { try workspace.selectTerminal(TerminalID(rawValue: 9)) }
    }
}
