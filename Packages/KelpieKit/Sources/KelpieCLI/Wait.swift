import ArgumentParser
import Foundation
import KelpieControl
import KelpieCore

struct Wait: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Wait for the next worker events and print one line for each, such as turn-finished terminal=7.",
        discussion: """
        Run one in the background and start a new one after each exit. Events that happen while none runs are queued \
        and printed by the next. When Kelpie quits or is unreachable it waits until Kelpie answers again and prints restarted. \
        It waits forever unless --timeout is given.
        """,
    )

    @OptionGroup var connection: Connection

    func run() {
        let deadline = connection.timeout.map { ContinuousClock.now + .milliseconds(Int($0 * 1000)) }
        var loop = WaitLoop(socket: connection.resolvePath().value, timeout: connection.timeout ?? 0)
        while true {
            let remaining = deadline.map { ContinuousClock.now.duration(to: $0) }
            if let remaining, remaining <= .zero { Output.fail(.client(.timeout, socket: loop.socket, timeout: loop.timeout)) }
            let limit = loop.request == .ping ? min(remaining ?? WaitLoop.pingTimeout, WaitLoop.pingTimeout) : remaining ?? .zero
            switch loop.step(after: connection.attempt(loop.request, timeout: limit)) {
            case let .print(lines):
                FileHandle.standardOutput.write(Data(lines.map { $0 + "\n" }.joined().utf8))
                return
            case .retry:
                Thread.sleep(forTimeInterval: 1)
            case let .fail(failure):
                Output.fail(failure)
            }
        }
    }
}

/// Decides what `kelpie wait` does after each reply. Once it lost Kelpie it only pings, and the first answer means Kelpie restarted.
struct WaitLoop {
    static let restarted = "restarted"
    static let pingTimeout: Duration = .seconds(5)

    enum Step: Equatable {
        case print([String])
        case retry
        case fail(CLIFailure)
    }

    let socket: String
    let timeout: Double
    private var lost = false

    init(socket: String, timeout: Double = 0) {
        self.socket = socket
        self.timeout = timeout
    }

    var request: ControlRequest {
        lost ? .ping : .wait
    }

    mutating func step(after result: Result<ControlResponse, ControlClientError>) -> Step {
        switch result {
        case let .success(.events(events)) where !events.isEmpty:
            return .print(events.map(\.line))
        case .success(.pong) where lost:
            return .print([Self.restarted])
        case .success(.events), .failure(.unreachable), .failure(.closed):
            lost = true
            return .retry
        case .failure(.timeout) where lost:
            return .retry
        case let .success(.failure(reason)):
            return .fail(.app(reason))
        case let .failure(error):
            return .fail(.client(error, socket: socket, timeout: timeout))
        case let .success(response):
            return .fail(.client(.protocolViolation("unexpected \(response)"), socket: socket, timeout: timeout))
        }
    }
}
