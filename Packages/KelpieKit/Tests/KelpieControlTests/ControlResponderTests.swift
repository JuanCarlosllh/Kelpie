import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

@MainActor
private final class FixedState: AppStateReporting {
    let value = AppSnapshot(version: "1.0 (7)", windows: [])
    func snapshot() -> AppSnapshot { value }
}

@MainActor
private final class StubCapture: WindowCapturing {
    var result: Result<Data, CaptureError> = .success(Data([0x89, 0x50]))
    private(set) var requestedWindow: Int??

    func capture(window: Int?) throws(CaptureError) -> Data {
        requestedWindow = window
        return try result.get()
    }
}

@MainActor
private final class FixedTerminals: TerminalHosting {
    var texts: [TerminalID: String] = [:]

    func open(_: TerminalLaunch) async throws(TerminalError) -> TerminalID {
        throw .unavailable
    }

    func close(_ id: TerminalID?, force _: Bool) throws(TerminalError) {
        _ = try text(of: id)
    }

    func text(of id: TerminalID?) throws(TerminalError) -> String {
        guard let id else {
            guard let first = texts.keys.min() else { throw .noTerminal }
            return texts[first] ?? ""
        }
        guard let text = texts[id] else { throw .unknown(id) }
        return text
    }
}

@MainActor
struct ControlResponderTests {
    private let registry = CommandRegistry()
    private let state = FixedState()
    private let capture = StubCapture()
    private let terminals = FixedTerminals()
    private let identity = AppIdentity(version: "1.0 (7)", pid: 99, bundlePath: "/Apps/Kelpie.app")

    private var responder: ControlResponder {
        ControlResponder(registry: registry, state: state, capture: capture, terminals: terminals, identity: identity)
    }

    private func respond(_ request: ControlRequest, age: Duration = .zero) async -> ControlResponse {
        await responder.respond(to: request, receivedAt: .now.advanced(by: .zero - age))
    }

    @Test func invokeRunsTheCommandWithItsArguments() async {
        var received: [String: String]?
        registry.register(CommandDescriptor(id: "window.new", title: "New Window")) { received = $0 }

        #expect(await respond(.invoke(id: "window.new", arguments: ["focus": "true"])) == .invoked(id: "window.new"))
        #expect(received == ["focus": "true"])
    }

    @Test func unknownCommandsAreReportedNotIgnored() async {
        #expect(await respond(.invoke(id: "nope", arguments: [:])) == .failure(reason: .unknownCommand(id: "nope")))
    }

    @Test func handlersCanRejectTheirArguments() async {
        registry.register(CommandDescriptor(id: "window.focus", title: "Focus")) { _ in
            throw CommandError.invalidArguments("missing number")
        }

        #expect(await respond(.invoke(id: "window.focus", arguments: [:])) == .failure(reason: .invalidArguments(reason: "missing number")))
    }

    @Test func handlerFailuresSurfaceTheirDescription() async {
        struct DiskFull: Error, CustomStringConvertible { var description: String { "disk full" } }
        registry.register(CommandDescriptor(id: "app.save", title: "Save")) { _ in throw DiskFull() }

        #expect(await respond(.invoke(id: "app.save", arguments: [:])) == .failure(reason: .commandFailed(reason: "disk full")))
    }

    @Test func expiredRequestsAreDroppedSoARetryNeverRunsTwice() async {
        var runs = 0
        registry.register(CommandDescriptor(id: "window.new", title: "New Window")) { _ in runs += 1 }

        #expect(await respond(.invoke(id: "window.new", arguments: [:]), age: .seconds(5)) == .failure(reason: .expired))
        #expect(runs == 0)
    }

    /// The events belong to the orchestrator, so a script on the main socket cannot take them.
    @Test func onlyTheOrchestratorsSocketAnswersWait() async {
        #expect(await respond(.wait) == .failure(reason: .commandFailed(reason: "only the orchestrator's socket answers wait")))
    }

    @Test func screenshotReturnsTheCapturedWindow() async {
        #expect(await respond(.screenshot(window: 7)) == .screenshot(png: Data([0x89, 0x50])))
        #expect(capture.requestedWindow == .some(7))
    }

    @Test func missingWindowIsReported() async {
        capture.result = .failure(.noWindow)

        #expect(await respond(.screenshot(window: nil)) == .failure(reason: .noWindow))
    }

    @Test func pingIdentifiesTheRunningApp() async {
        #expect(await respond(.ping) == .pong(version: "1.0 (7)", pid: 99, bundlePath: "/Apps/Kelpie.app"))
    }

    @Test func stateAndCommandsReflectTheLiveApp() async {
        registry.register(CommandDescriptor(id: "window.new", title: "New Window")) { _ in }

        #expect(await respond(.state) == .state(snapshot: state.value))
        #expect(await respond(.commands) == .commands(descriptors: [CommandDescriptor(id: "window.new", title: "New Window")]))
    }

    @Test func readingWithoutAnyTerminalIsReported() async {
        #expect(await respond(.terminalText(terminal: nil, lines: nil)) == .failure(reason: .noTerminal))
    }

    @Test func readingAnUnknownTerminalNamesIt() async {
        terminals.texts = [TerminalID(rawValue: 1): "ok"]

        #expect(await respond(.terminalText(terminal: TerminalID(rawValue: 9), lines: nil)) == .failure(reason: .unknownTerminal(id: TerminalID(rawValue: 9))))
    }

    @Test func readingReturnsOnlyTheRequestedTail() async {
        terminals.texts = [TerminalID(rawValue: 1): "one\ntwo\nthree"]

        #expect(await respond(.terminalText(terminal: nil, lines: 2)) == .terminalText(text: "two\nthree", truncated: false))
    }

    @Test func aLineCountBelowOneIsRejected() async {
        terminals.texts = [TerminalID(rawValue: 1): "ok"]

        #expect(await respond(.terminalText(terminal: nil, lines: 0)) == .failure(reason: .invalidArguments(reason: "lines must be at least 1")))
    }

    @Test func terminalErrorsFromCommandsKeepTheirMeaning() async {
        registry.register(CommandDescriptor(id: "terminal.close", title: "Close Terminal")) { [terminals] _ in
            try terminals.close(TerminalID(rawValue: 4), force: false)
        }

        #expect(await respond(.invoke(id: "terminal.close", arguments: [:])) == .failure(reason: .unknownTerminal(id: TerminalID(rawValue: 4))))
    }

    @Test func aRefusedCloseTellsTheScriptWhatRunsAndHowToForceIt() async {
        registry.register(CommandDescriptor(id: "terminal.close", title: "Close Terminal")) { _ in
            throw TerminalError.running("sleep in terminal 3")
        }

        let reason = "still running: sleep in terminal 3, pass force=true to stop anyway"
        #expect(await respond(.invoke(id: "terminal.close", arguments: [:])) == .failure(reason: .commandFailed(reason: reason)))
    }

    @Test func anUnavailableEngineGivesAClearReason() async {
        registry.register(CommandDescriptor(id: "terminal.new", title: "New Terminal")) { [terminals] _ in
            _ = try await terminals.open(TerminalLaunch(command: nil, workingDirectory: "/", environment: [:]))
        }

        #expect(await respond(.invoke(id: "terminal.new", arguments: [:])) ==
            .failure(reason: .commandFailed(reason: "the terminal engine is unavailable, see scripts/logs.sh")))
    }
}
