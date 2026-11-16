@testable import KelpieCore
import Testing

struct ProjectColorTests {
    @Test func aRequestTakesAColorNameOrNoneToClearIt() throws {
        #expect(try ProjectColorRequest(arguments: ["project": "2", "color": "teal"]) == ProjectColorRequest(project: ProjectID(rawValue: 2), color: .teal))
        #expect(try ProjectColorRequest(arguments: ["color": "none"]) == ProjectColorRequest(project: nil, color: nil))
    }

    @Test func aRequestNamesTheColorsItAccepts() {
        #expect(throws: CommandError.invalidArguments("color is required")) { try ProjectColorRequest(arguments: ["project": "1"]) }
        #expect(throws: CommandError.invalidArguments("color must be one of none, red, orange, yellow, green, teal, blue, indigo, purple, pink")) {
            try ProjectColorRequest(arguments: ["color": "Teal"])
        }
        #expect(throws: CommandError.invalidArguments("unknown argument space")) { try ProjectColorRequest(arguments: ["color": "red", "space": "1"]) }
    }

    @Test func aColorMarksOnlyItsProjectAndNoneTakesItAway() throws {
        var workspace = Workspace()
        let first = workspace.add(folder: "/a")
        workspace.add(folder: "/b")

        try workspace.setColor(.indigo, of: first)
        #expect(workspace.projects.map(\.color) == [.indigo, nil])

        try workspace.setColor(nil, of: first)
        #expect(workspace.projects.map(\.color) == [nil, nil])
    }

    /// The colour lives in the saved projects, so the store writes it and a relaunch keeps it.
    @Test func aColorChangesWhatTheStoreSaves() throws {
        var workspace = Workspace()
        workspace.add(folder: "/a")
        let before = workspace.saved

        try workspace.setColor(.green, of: nil)

        #expect(workspace.saved != before)
    }

    @Test func withoutAProjectArgumentTheSelectedProjectTakesTheColorAndNeverTheScratchpad() throws {
        var workspace = Workspace()
        let first = workspace.add(folder: "/a")
        let second = workspace.add(folder: "/b")

        try workspace.setColor(.pink, of: nil)
        #expect(workspace.project(second)?.color == .pink)
        #expect(workspace.project(first)?.color == nil)

        try workspace.select(.scratchpad)
        #expect(throws: CommandError.invalidArguments("the Scratchpad is selected, so pass project=N")) { try workspace.setColor(.red, of: nil) }
        #expect(throws: CommandError.invalidArguments("no project 9")) { try workspace.setColor(.red, of: ProjectID(rawValue: 9)) }
    }
}
