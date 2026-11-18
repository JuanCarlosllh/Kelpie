import Darwin
import Foundation
@testable import KelpieControl
import KelpieCore
import Testing

@MainActor
@Suite(.serialized)
final class OrchestratorWaitTests {
    private let directory = "/tmp/kelpie-test-\(UUID().uuidString.prefix(8))"
    private let path: SocketPath
    private let events = WorkerEvents()
    private let identity = AppIdentity(version: "1.0 (7)", pid: 99, bundlePath: "/Apps/Kelpie.app")
    private let finished = WorkerEvent(.turnFinished, terminal: TerminalID(rawValue: 7))
    private let ended = WorkerEvent(.ended, terminal: TerminalID(rawValue: 8))

    init() throws {
        path = try SocketPath(directory + "/o.sock")
    }

    deinit {
        try? FileManager.default.removeItem(atPath: directory)
    }

    private var responder: OrchestratorResponder {
        OrchestratorResponder(registry: CommandRegistry(), identity: identity, commands: [], events: events)
    }

    private func start() throws -> ControlServer {
        try ControlServer.start(at: path, responder: responder)
    }

    /// A zero timeout leaves the socket blocking, as `kelpie wait` reads it.
    private func send(_ request: ControlRequest, timeout: Duration = .zero) async -> ControlResponse? {
        let client = ControlClient(path: path, timeout: timeout)
        return await withCheckedContinuation { continuation in
            DispatchQueue.global().async { continuation.resume(returning: try? client.send(request)) }
        }
    }

    private func connectAndLeave(after request: ControlRequest) throws {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        var address = POSIXSocket.address(for: path)
        #expect(POSIXSocket.connect(fd, to: &address) == 0)
        try POSIXSocket.writeAll(fd, LineCodec.encode(request))
        close(fd)
    }

    @Test func listeningSaysWhetherAWaitRunsAndCountsTheQueue() async throws {
        let server = try start()

        #expect(await send(.listening, timeout: .seconds(2)) == .listening(isListening: false, queued: 0))
        events.raise(finished)
        #expect(await send(.listening, timeout: .seconds(2)) == .listening(isListening: false, queued: 1))
        #expect(await send(.wait) == .events(events: [finished]))
        #expect(await send(.listening, timeout: .seconds(2)) == .listening(isListening: true, queued: 0))
        await server.shutdown()
    }

    @Test func aWaitStaysOpenPastTheDeadlineWhileOtherRequestsAnswer() async throws {
        let server = try start()
        let wait = Task { await send(.wait) }

        try await Task.sleep(for: ControlResponder.deadline + .milliseconds(500))
        #expect(await send(.ping, timeout: .seconds(2)) == .pong(version: "1.0 (7)", pid: 99, bundlePath: "/Apps/Kelpie.app"))
        events.raise(finished)

        #expect(await wait.value == .events(events: [finished]))
        await server.shutdown()
    }

    @Test func aWaitAnswersAtOnceWithEveryEventQueuedBeforeIt() async throws {
        let server = try start()
        events.raise(finished)
        events.raise(ended)

        #expect(await send(.wait, timeout: .seconds(2)) == .events(events: [finished, ended]))
        await server.shutdown()
    }

    @Test func aCallerThatLeavesTakesNoEvent() async throws {
        let server = try start()

        try connectAndLeave(after: .wait)
        try await Task.sleep(for: .milliseconds(200))
        events.raise(finished)

        #expect(await send(.wait, timeout: .seconds(2)) == .events(events: [finished]))
        await server.shutdown()
    }

    @Test func eventsWhoseReplyCouldNotBeWrittenStayQueued() async {
        await responder.undelivered(.events(events: [finished]))
        events.raise(ended)

        #expect(await responder.respond(to: .wait, receivedAt: .now) == .events(events: [finished, ended]))
    }

    @Test func aWaitThatQueuedTooLongIsDroppedLikeAnyRequest() async {
        #expect(await responder.respond(to: .wait, receivedAt: .now.advanced(by: .seconds(-5))) == .failure(reason: .expired))
    }

    @Test func shuttingDownClosesAPendingWaitWithNoReply() async throws {
        let server = try start()
        let wait = Task { await send(.wait) }
        try await Task.sleep(for: .milliseconds(200))

        let clock = ContinuousClock()
        let took = await clock.measure { await server.shutdown() }

        #expect(await wait.value == nil)
        #expect(took < .seconds(1))
    }

    /// `app.quit` terminates inside a main-queue job, so the cancelled wait cannot reach the main actor while the server shuts down.
    @Test func shuttingDownWhileTheMainActorIsBusyClosesAPendingWaitPromptly() async throws {
        let server = try start()
        let wait = Task { await send(.wait) }
        try await Task.sleep(for: .milliseconds(200))

        let took = Self.blockMainActor { await server.shutdown() }

        #expect(took < .seconds(1))
        #expect(await wait.value == nil)
        events.raise(finished)
        #expect(await responder.respond(to: .wait, receivedAt: .now) == .events(events: [finished]))
    }

    private static func blockMainActor(during work: @escaping @Sendable () async -> Void) -> Duration {
        let done = DispatchSemaphore(value: 0)
        let clock = ContinuousClock()
        return clock.measure {
            Task.detached {
                await work()
                done.signal()
            }
            _ = done.wait(timeout: .now() + 5)
        }
    }
}
