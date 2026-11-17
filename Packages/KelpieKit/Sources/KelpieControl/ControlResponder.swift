import KelpieCore

@MainActor
public final class ControlResponder: ControlResponding {
    public static let deadline: Duration = .seconds(4)

    private let registry: CommandRegistry
    private let state: any AppStateReporting
    private let capture: any WindowCapturing
    private let terminals: any TerminalHosting
    private let identity: AppIdentity

    public init(
        registry: CommandRegistry,
        state: any AppStateReporting,
        capture: any WindowCapturing,
        terminals: any TerminalHosting,
        identity: AppIdentity,
    ) {
        self.registry = registry
        self.state = state
        self.capture = capture
        self.terminals = terminals
        self.identity = identity
    }

    public nonisolated func respond(to request: ControlRequest, receivedAt: ContinuousClock.Instant) async -> ControlResponse {
        await handle(request, receivedAt: receivedAt)
    }

    private func handle(_ request: ControlRequest, receivedAt: ContinuousClock.Instant) async -> ControlResponse {
        guard receivedAt.duration(to: .now) < Self.deadline else {
            Log.control.warning("dropped a request that waited longer than the deadline")
            return .failure(reason: .expired)
        }
        switch request {
        case .ping:
            return .pong(version: identity.version, pid: identity.pid, bundlePath: identity.bundlePath)
        case .state:
            return .state(snapshot: state.snapshot())
        case .commands:
            return .commands(descriptors: registry.descriptors)
        case let .invoke(id, arguments):
            return await registry.respond(invoking: id, arguments: arguments)
        case let .screenshot(window):
            return await screenshot(window)
        case let .terminalText(terminal, lines):
            return terminalText(terminal, lines: lines)
        case .wait, .listening:
            return .failure(reason: .commandFailed(reason: "only the orchestrator's socket answers wait"))
        }
    }

    private func screenshot(_ window: Int?) async -> ControlResponse {
        do throws(CaptureError) {
            return try await .screenshot(png: capture.capture(window: window))
        } catch {
            switch error {
            case .noWindow: return .failure(reason: .noWindow)
            case .renderFailed: return .failure(reason: .commandFailed(reason: "the window could not be rendered"))
            }
        }
    }

    private func terminalText(_ terminal: TerminalID?, lines: Int?) -> ControlResponse {
        if let lines, lines < 1 { return .failure(reason: .invalidArguments(reason: "lines must be at least 1")) }
        do throws(TerminalError) {
            let text = try TerminalText(terminals.text(of: terminal), lines: lines)
            return .terminalText(text: text.text, truncated: text.truncated)
        } catch {
            return .failure(reason: ControlFailure(error))
        }
    }
}
