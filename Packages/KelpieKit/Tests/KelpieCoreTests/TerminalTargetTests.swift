@testable import KelpieCore
import Testing

struct TerminalTargetTests {
    @Test func noArgumentMeansTheFrontmostTerminal() throws {
        #expect(try TerminalID.target(in: [:]) == nil)
    }

    @Test func aNumberNamesTheTerminal() throws {
        #expect(try TerminalID.target(in: ["terminal": "3"]) == TerminalID(rawValue: 3))
    }

    @Test(arguments: [
        (["terminal": "abc"], "terminal must be a terminal ID from kelpie state"),
        (["terminal": "0"], "terminal must be a terminal ID from kelpie state"),
        (["window": "2"], "unknown argument window"),
    ])
    func badTargetsAreRejected(arguments: [String: String], reason: String) {
        #expect(throws: CommandError.invalidArguments(reason)) { try TerminalID.target(in: arguments) }
    }
}
