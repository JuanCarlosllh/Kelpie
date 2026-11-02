import CoreGraphics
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

    @Test func selectingATerminalFocusesItsPaneAndItsSpace() throws {
        var workspace = Workspace()
        let id = workspace.add(folder: "/a")
        workspace.attach(one, to: .project(id))
        try workspace.split(nil, side: .right, with: two)
        try workspace.select(.scratchpad)

        try workspace.selectTerminal(one)

        #expect(workspace.selected == .project(id))
        #expect(workspace.layout(of: .project(id)).focused == PaneID(rawValue: 1))
        #expect(workspace.focusedTerminal == one)
    }

    @Test func paneIDsAreUniqueAcrossSpacesSoAPaneArgumentNamesOnePane() {
        var workspace = Workspace()
        let id = workspace.add(folder: "/a")
        workspace.attach(one, to: .scratchpad)
        workspace.attach(two, to: .project(id))

        #expect(workspace.layout(of: .scratchpad).panes.map(\.id) == [PaneID(rawValue: 1)])
        #expect(workspace.layout(of: .project(id)).panes.map(\.id) == [PaneID(rawValue: 2)])
        #expect(workspace.space(of: PaneID(rawValue: 2)) == .project(id))
    }

    @Test func aPaneArgumentWorksInAHiddenSpaceWithoutSwitchingToIt() throws {
        var workspace = Workspace()
        let id = workspace.add(folder: "/a")
        workspace.attach(one, to: .project(id))
        try workspace.select(.scratchpad)

        try workspace.open(two, in: PaneID(rawValue: 1))
        try workspace.split(PaneID(rawValue: 1), side: .down, with: three)

        #expect(workspace.selected == .scratchpad)
        #expect(workspace.terminals(in: .project(id)) == [one, two, three])
    }

    @Test func terminalsFollowLeafOrderAndRemovingAProjectHandsBackEveryPane() throws {
        var workspace = Workspace()
        let id = workspace.add(folder: "/a")
        workspace.attach(one, to: .project(id))
        try workspace.split(nil, side: .left, with: two)
        workspace.attach(three, to: .project(id))

        #expect(workspace.terminals(in: .project(id)) == [two, three, one])
        #expect(try workspace.remove(id) == [two, three, one])
        #expect(workspace.layout(of: .project(id)).root == nil)
    }

    @Test func aSplitOrMoveCannotCrossSpaces() throws {
        var workspace = Workspace()
        let id = workspace.add(folder: "/a")
        workspace.attach(one, to: .project(id))
        workspace.attach(two, to: .scratchpad)
        let scratchPane = try #require(workspace.layout(of: .scratchpad).focused)

        let message = CommandError.invalidArguments("terminal 1 and pane \(scratchPane.rawValue) are in different spaces")
        #expect(throws: message) { try workspace.move(one, to: scratchPane, index: nil) }
        #expect(throws: message) { try workspace.split(scratchPane, side: .right, with: one) }
        #expect(throws: CommandError.invalidArguments("no pane 9")) { try workspace.move(one, to: PaneID(rawValue: 9), index: nil) }
    }

    @Test func closingTheLastTerminalOfASpaceEmptiesItsLayout() {
        var workspace = Workspace()
        workspace.attach(one, to: .scratchpad)

        workspace.detach(one)

        #expect(workspace.layout(of: .scratchpad) == PaneLayout())
    }

    @Test func paneCommandsWithoutAPaneActOnTheSelectedSpaceOnly() throws {
        var workspace = Workspace()
        workspace.attach(one, to: .scratchpad)
        try workspace.split(nil, side: .right, with: two)
        let id = workspace.add(folder: "/a")
        workspace.attach(three, to: .project(id))
        try workspace.split(nil, side: .down, with: TerminalID(rawValue: 4))
        let scratchpad = workspace.layout(of: .scratchpad)

        workspace.focus(.previous)
        workspace.selectTab(offset: 1)
        workspace.equalize()
        try workspace.resize(nil, toward: .down, ratio: 0.3)
        try workspace.resize(nil, toward: .up, points: 0, in: CGRect(x: 0, y: 0, width: 100, height: 100))
        try workspace.toggleZoom(nil)

        #expect(workspace.layout(of: .scratchpad) == scratchpad)
        #expect(workspace.focusedTerminal == three)
        #expect(workspace.layout(of: .project(id)).zoomed == PaneID(rawValue: 3))
        #expect(throws: CommandError.invalidArguments("no pane 9")) { try workspace.toggleZoom(PaneID(rawValue: 9)) }
    }

    @Test func aSplitWithoutAPaneCannotPullATerminalFromAnotherSpace() throws {
        var workspace = Workspace()
        workspace.attach(one, to: .scratchpad)
        let id = workspace.add(folder: "/a")
        workspace.attach(two, to: .project(id))

        #expect(throws: CommandError.invalidArguments("terminal 1 is not in the selected space")) {
            try workspace.split(nil, side: .right, with: one)
        }
        #expect(workspace.terminals(in: .project(id)) == [two])
    }

    @Test func aMovedProjectLandsAtTheIndexCountedWithoutIt() throws {
        var workspace = Workspace()
        let first = workspace.add(folder: "/a")
        let second = workspace.add(folder: "/b")
        let third = workspace.add(folder: "/c")

        try workspace.move(third, to: 0)
        #expect(workspace.projects.map(\.id) == [third, first, second])
        try workspace.move(third, to: 2)
        #expect(workspace.projects.map(\.id) == [first, second, third])
        try workspace.move(first, to: 99)
        #expect(workspace.projects.map(\.id) == [second, third, first])
    }

    /// The project the user just moved is the one they are looking at.
    @Test func aMoveSelectsTheMovedProjectKeepsItsTerminalsAndANewProjectStillLandsAtTheEnd() throws {
        var workspace = Workspace()
        let first = workspace.add(folder: "/a")
        let second = workspace.add(folder: "/b")
        workspace.attach(one, to: .project(first))

        try workspace.move(first, to: 1)
        #expect(workspace.selected == .project(first))
        #expect(workspace.terminals(in: .project(first)) == [one])

        let third = workspace.add(folder: "/c")
        #expect(workspace.projects.map(\.id) == [second, first, third])
        #expect(third == ProjectID(rawValue: 3))
    }

    @Test func aMoveOfTheSelectedProjectToItsOwnPlaceLeavesTheSavedWorkspaceEqualSoNothingIsWritten() throws {
        var workspace = Workspace()
        workspace.add(folder: "/a")
        let second = workspace.add(folder: "/b")
        let before = workspace.saved

        try workspace.move(second, to: 1)

        #expect(workspace.saved == before)
    }

    @Test func aMoveWithoutAnIDMovesTheSelectedProjectAndNeverTheScratchpad() throws {
        var workspace = Workspace()
        let first = workspace.add(folder: "/a")
        let second = workspace.add(folder: "/b")

        try workspace.move(nil, to: 0)
        #expect(workspace.projects.map(\.id) == [second, first])

        try workspace.select(.scratchpad)
        #expect(throws: CommandError.invalidArguments("the Scratchpad is selected, so pass project=N")) { try workspace.move(nil, to: 0) }
        #expect(throws: CommandError.invalidArguments("no project 9")) { try workspace.move(ProjectID(rawValue: 9), to: 0) }
    }
}
