@testable import KelpieCore
import Testing

struct WorkspaceWorkerTests {
    private func workspace() -> Workspace {
        var workspace = Workspace()
        workspace.add(folder: "/work/app")
        workspace.add(folder: "/src/Kelpie")
        workspace.add(folder: "/other/app")
        return workspace
    }

    /// The orchestrator's socket has no state, so it names a project as the user does.
    @Test(arguments: [("2", 2), ("Kelpie", 2), ("kelpie", 2), ("/src/Kelpie", 2), ("/src/Kelpie/", 2), ("/work/app", 1)])
    func aProjectIsFoundByIDNameOrFolder(text: String, id: Int) throws {
        #expect(try workspace().project(matching: text).id == ProjectID(rawValue: id))
    }

    @Test func aNameTwoProjectsShareNeedsTheFolder() {
        #expect(throws: CommandError.invalidArguments("2 projects are named app, so pass the folder: /work/app, /other/app")) {
            try workspace().project(matching: "app")
        }
    }

    @Test func anUnknownProjectListsTheProjectsThereAre() {
        #expect(throws: CommandError.invalidArguments("no project ghost, the projects are app, Kelpie, app")) {
            try workspace().project(matching: "ghost")
        }
        #expect(throws: CommandError.invalidArguments("no project 9, the projects are none")) { try Workspace().project(matching: "9") }
    }

    @Test func aWorkerTerminalIsFoundAgainByItsSession() throws {
        var workspace = Workspace()
        let (id, session) = workspace.newTerminal()
        workspace.attach(id, to: .scratchpad)

        #expect(workspace.terminal(holding: session) == id)
        #expect(try workspace.terminal(holding: #require(SessionID(rawValue: "ffffffffffff"))) == nil)
    }
}
