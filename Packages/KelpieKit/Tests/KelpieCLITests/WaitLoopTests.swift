import Darwin
@testable import KelpieCLI
import KelpieControl
import KelpieCore
import Testing

struct WaitLoopTests {
    private let finished = WorkerEvent(.turnFinished, terminal: TerminalID(rawValue: 7))
    private let stopped = WorkerEvent(.stopped, terminal: TerminalID(rawValue: 9))
    private let pong = ControlResponse.pong(version: "1", pid: 4, bundlePath: "/K.app")

    @Test func eventsPrintOneLineEach() {
        var loop = WaitLoop(socket: "/tmp/o.sock")

        #expect(loop.request == .wait)
        #expect(loop.step(after: .success(.events(events: [finished, stopped]))) == .print(["turn-finished terminal=7", "stopped terminal=9"]))
    }

    /// Terminal IDs change when Kelpie relaunches, so the orchestrator must list its workers again.
    @Test(arguments: [
        Result<ControlResponse, ControlClientError>.success(.events(events: [])),
        .failure(.closed),
        .failure(.unreachable(errno: ECONNREFUSED)),
    ])
    func aWaitThatLosesKelpiePingsUntilItAnswersAndThenSaysItRestarted(lost: Result<ControlResponse, ControlClientError>) {
        var loop = WaitLoop(socket: "/tmp/o.sock")

        #expect(loop.step(after: lost) == .retry)
        #expect(loop.request == .ping)
        #expect(loop.step(after: .failure(.unreachable(errno: ENOENT))) == .retry)
        #expect(loop.step(after: .failure(.timeout)) == .retry)
        #expect(loop.step(after: .success(pong)) == .print(["restarted"]))
    }

    @Test func aRefusedWaitFailsWithTheAppsReason() {
        var loop = WaitLoop(socket: "/tmp/o.sock")

        #expect(loop.step(after: .success(.failure(reason: .expired))) == .fail(.app(.expired)))
    }

    @Test func aWaitThatOutlivesItsTimeoutFails() {
        var loop = WaitLoop(socket: "/tmp/o.sock")

        guard case let .fail(failure) = loop.step(after: .failure(.timeout)) else { return #expect(Bool(false)) }
        #expect(failure.status == .timeout)
    }

    @Test func waitTakesNoArguments() throws {
        #expect(throws: (any Error).self) { try Kelpie.parseAsRoot(["wait", "extra"]) }
        _ = try Kelpie.parseAsRoot(["wait", "--timeout", "3"])
    }
}
