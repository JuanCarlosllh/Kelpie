import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

@MainActor
@Suite(.serialized)
final class OrchestratorSocketTests {
    private let directory = "/tmp/kelpie-test-\(UUID().uuidString.prefix(8))"
    private let path: SocketPath
    private let registry = CommandRegistry()
    private let identity = AppIdentity(version: "1.0 (7)", pid: 99, bundlePath: "/Apps/Kelpie.app")
    private let worker = WorkerSnapshot(terminal: TerminalID(rawValue: 5), project: "app", worktree: "/w/app/x", branch: "x", agent: .running)
    private var quits = 0
    private var decisions = 0

    init() throws {
        path = try SocketPath(directory + "/o.sock")
        registry.register(answering: CommandDescriptor(id: "worker.list", title: "List Workers")) { [worker] _ in .workers([worker]) }
        registry.register(CommandDescriptor(id: "app.quit", title: "Quit Kelpie")) { [weak self] _ in self?.quits += 1 }
        for decision in [CommandDescriptor.grantApproval, .refuseApproval] {
            registry.register(decision) { [weak self] _ in self?.decisions += 1 }
        }
    }

    deinit {
        try? FileManager.default.removeItem(atPath: directory)
    }

    /// Each request goes over its own connection to a real server, as the command-line tool sends it.
    private func send(_ requests: ControlRequest...) async throws -> [ControlResponse?] {
        let commands = Set(CommandDescriptor.orchestration.map(\.id) + ["worker.list"])
        let responder = OrchestratorResponder(registry: registry, identity: identity, commands: commands, events: WorkerEvents())
        let server = try ControlServer.start(at: path, responder: responder)
        var responses: [ControlResponse?] = []
        for request in requests {
            let client = ControlClient(path: path, timeout: .seconds(2))
            await responses.append(withCheckedContinuation { continuation in
                DispatchQueue.global().async { continuation.resume(returning: try? client.send(request)) }
            })
        }
        await server.shutdown()
        return responses
    }

    @Test func anOrchestrationCommandRunsAndAnswersWithItsOutput() async throws {
        #expect(try await send(.invoke(id: "worker.list", arguments: [:])) == [.answered(id: "worker.list", output: .workers([worker]))])
    }

    @Test func anyOtherCommandIsRefusedAndNeverRuns() async throws {
        #expect(try await send(.invoke(id: "app.quit", arguments: [:])) == [.failure(reason: .orchestratorOnly(request: "app.quit"))])
        #expect(quits == 0)
    }

    @Test func stateScreenshotsAndTerminalTextStayOnTheMainSocket() async throws {
        let responses = try await send(.state, .screenshot(window: nil), .terminalText(terminal: nil, lines: nil))

        #expect(responses == ["state", "screenshot", "text"].map { .failure(reason: .orchestratorOnly(request: $0)) })
    }

    @Test func commandsListsOnlyWhatTheSocketRuns() async throws {
        let responses = try await send(.commands, .ping)

        #expect(responses == [
            .commands(descriptors: [CommandDescriptor(id: "worker.list", title: "List Workers")]),
            .pong(version: "1.0 (7)", pid: 99, bundlePath: "/Apps/Kelpie.app"),
        ])
    }

    @Test func onlyTheUserGrantsOrRefusesAnApproval() async throws {
        let responses = try await send(
            .invoke(id: "approval.grant", arguments: ["terminal": "5"]),
            .invoke(id: "approval.refuse", arguments: ["terminal": "5"]),
        )

        #expect(responses == ["approval.grant", "approval.refuse"].map { .failure(reason: .orchestratorOnly(request: $0)) })
        #expect(decisions == 0)
    }
}
