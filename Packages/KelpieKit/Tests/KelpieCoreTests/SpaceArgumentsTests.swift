@testable import KelpieCore
import Testing

struct SpaceArgumentsTests {
    @Test func spacesRoundTripThroughTheirArgument() throws {
        for space in [Space.scratchpad, .orchestrator, .project(ProjectID(rawValue: 3)), .worktree("/work/kelpie-x")] {
            #expect(try Space(argument: space.argument) == space)
        }
        #expect(try Space(argument: "orchestrator") == .orchestrator)
        #expect(try Space(argument: "3") == .project(ProjectID(rawValue: 3)))
        #expect(try Space(argument: "/work/kelpie-x") == .worktree("/work/kelpie-x"))
    }

    @Test(arguments: ["0", "-1", "x", "", "Scratchpad", "Orchestrator", "work/kelpie-x", "~/kelpie-x"])
    func anythingElseIsNotASpace(argument: String) {
        #expect(throws: CommandError.invalidArguments("space must be orchestrator, scratchpad, a project ID or a worktree path from kelpie state")) {
            try Space(argument: argument)
        }
    }

    @Test func aWorktreeArgumentResolvesToThePathGitReports() throws {
        #expect(try Space.target(in: ["space": "/tmp"]) == .worktree("/private/tmp"))
        #expect(try Space.target(in: ["space": "/no/such/worktree"]) == .worktree("/no/such/worktree"))
    }

    @Test func spaceSelectNeedsExactlyASpace() throws {
        #expect(try Space.target(in: ["space": "scratchpad"]) == .scratchpad)
        #expect(throws: CommandError.invalidArguments("space is required")) { try Space.target(in: [:]) }
        #expect(throws: CommandError.invalidArguments("unknown argument project")) {
            try Space.target(in: ["space": "1", "project": "1"])
        }
    }

    @Test func noProjectArgumentMeansTheSelectedProject() throws {
        #expect(try ProjectID.target(in: [:]) == nil)
        #expect(try ProjectID.target(in: ["project": "2"]) == ProjectID(rawValue: 2))
    }

    @Test(arguments: [
        (["project": "abc"], "project must be a project ID from kelpie state"),
        (["project": "0"], "project must be a project ID from kelpie state"),
        (["space": "1"], "unknown argument space"),
    ])
    func badProjectTargetsAreRejected(arguments: [String: String], reason: String) {
        #expect(throws: CommandError.invalidArguments(reason)) { try ProjectID.target(in: arguments) }
    }

    @Test func aProjectMoveTakesAnIndexAndTheSelectedProjectWithoutAProject() throws {
        #expect(try ProjectMoveRequest(arguments: ["project": "2", "index": "0"]) == ProjectMoveRequest(project: ProjectID(rawValue: 2), index: 0))
        #expect(try ProjectMoveRequest(arguments: ["index": "3"]) == ProjectMoveRequest(project: nil, index: 3))
    }

    @Test(arguments: [
        ([:], "index is required"),
        (["index": "-1"], "index must be 0 or more"),
        (["index": "x"], "index must be 0 or more"),
        (["index": ""], "index must be 0 or more"),
        (["project": "0", "index": "1"], "project must be a project ID from kelpie state"),
        (["index": "1", "space": "1"], "unknown argument space"),
    ])
    func badProjectMovesAreRejected(arguments: [String: String], reason: String) {
        #expect(throws: CommandError.invalidArguments(reason)) { try ProjectMoveRequest(arguments: arguments) }
    }
}
