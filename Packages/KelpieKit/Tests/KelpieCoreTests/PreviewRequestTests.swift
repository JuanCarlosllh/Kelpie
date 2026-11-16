import KelpieCore
import Testing

struct PreviewRequestTests {
    @Test func aTerminalPreviewsThatWorkerOnItsActivity() throws {
        #expect(try PreviewRequest(arguments: ["terminal": "7"]) == .worker(TerminalID(rawValue: 7), .activity))
        #expect(try PreviewRequest(arguments: ["terminal": "7", "tab": "terminal"]) == .worker(TerminalID(rawValue: 7), .terminal))
    }

    @Test func theOrchestratorShowsItsOwnActivity() throws {
        #expect(try PreviewRequest(arguments: ["orchestrator": "true"]) == .orchestrator)
    }

    @Test func noArgumentClosesThePreview() throws {
        #expect(try PreviewRequest(arguments: [:]) == .close)
    }

    @Test func aWrongCombinationIsRefused() {
        #expect(throws: CommandError.self) { try PreviewRequest(arguments: ["terminal": "7", "orchestrator": "true"]) }
        #expect(throws: CommandError.self) { try PreviewRequest(arguments: ["terminal": "7", "tab": "files"]) }
        #expect(throws: CommandError.self) { try PreviewRequest(arguments: ["orchestrator": "true", "tab": "terminal"]) }
        #expect(throws: CommandError.self) { try PreviewRequest(arguments: ["terminal": "x"]) }
        #expect(throws: CommandError.self) { try PreviewRequest(arguments: ["other": "1"]) }
    }
}
