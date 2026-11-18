import KelpieCore

/// The orchestrator's terminal reaches Kelpie only through this socket, which runs the orchestration commands and nothing else.
@MainActor
public final class OrchestratorResponder: ControlResponding {
    private let registry: CommandRegistry
    private let identity: AppIdentity
    private let commands: Set<CommandID>
    private let events: WorkerEvents

    public init(registry: CommandRegistry, identity: AppIdentity, commands: Set<CommandID>, events: WorkerEvents) {
        self.registry = registry
        self.identity = identity
        self.commands = commands
        self.events = events
    }

    public nonisolated func respond(to request: ControlRequest, receivedAt: ContinuousClock.Instant) async -> ControlResponse {
        await handle(request, receivedAt: receivedAt)
    }

    public nonisolated func undelivered(_ response: ControlResponse) async {
        guard case let .events(lost) = response, !lost.isEmpty else { return }
        await events.putBack(lost)
    }

    private func handle(_ request: ControlRequest, receivedAt: ContinuousClock.Instant) async -> ControlResponse {
        guard receivedAt.duration(to: .now) < ControlResponder.deadline else { return .failure(reason: .expired) }
        switch request {
        case .ping:
            return .pong(version: identity.version, pid: identity.pid, bundlePath: identity.bundlePath)
        case .commands:
            return .commands(descriptors: registry.descriptors.filter { commands.contains($0.id) })
        case let .invoke(id, arguments):
            guard commands.contains(id) else { return .failure(reason: .orchestratorOnly(request: id.rawValue)) }
            return await registry.respond(invoking: id, arguments: arguments)
        case .wait:
            return await .events(events: events.next())
        case .listening:
            return .listening(isListening: events.isListening(at: .now), queued: events.queued)
        case .state:
            return .failure(reason: .orchestratorOnly(request: "state"))
        case .screenshot:
            return .failure(reason: .orchestratorOnly(request: "screenshot"))
        case .terminalText:
            return .failure(reason: .orchestratorOnly(request: "text"))
        }
    }
}
