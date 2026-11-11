@testable import KelpieCore
import Testing

@MainActor
struct CommandRegistryTests {
    private struct Boom: Error, Equatable {}

    @Test func runPassesArgumentsToTheRegisteredHandler() async throws {
        let registry = CommandRegistry()
        var received: [String: String]?
        registry.register(CommandDescriptor(id: "window.new", title: "New Window")) { received = $0 }

        try await registry.run("window.new", arguments: ["focus": "true"])

        #expect(received == ["focus": "true"])
    }

    @Test func aCommandCanAnswerWithOutputAndOthersAnswerWithNone() async throws {
        let registry = CommandRegistry()
        let worker = WorkerSnapshot(terminal: TerminalID(rawValue: 3), project: "app", worktree: "/w/app/x", branch: "x", agent: .idle)
        registry.register(answering: CommandDescriptor(id: "worker.list", title: "List")) { _ in .workers([worker]) }
        registry.register(CommandDescriptor(id: "window.new", title: "New Window")) { _ in }

        #expect(try await registry.run("worker.list") == .workers([worker]))
        #expect(try await registry.run("window.new") == nil)
    }

    @Test func runRejectsUnknownCommandsSoCallersCanReportThem() async {
        let registry = CommandRegistry()

        await #expect(throws: CommandError.unknown("missing")) {
            try await registry.run("missing")
        }
    }

    @Test func runPropagatesHandlerErrorsUnchanged() async {
        let registry = CommandRegistry()
        registry.register(CommandDescriptor(id: "app.fail", title: "Fail")) { _ in throw Boom() }

        await #expect(throws: Boom()) {
            try await registry.run("app.fail")
        }
    }

    @Test func descriptorsKeepRegistrationOrderForStableMenusAndListings() {
        let registry = CommandRegistry()
        registry.register(CommandDescriptor(id: "b.second", title: "B")) { _ in }
        registry.register(CommandDescriptor(id: "a.first", title: "A")) { _ in }

        #expect(registry.descriptors.map(\.id) == ["b.second", "a.first"])
    }
}
