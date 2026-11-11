import Darwin
import KelpieControl
import KelpieCore

struct CLIFailure: Error, Equatable, Encodable {
    let status: ExitReason
    let kind: String
    let message: String

    enum CodingKeys: String, CodingKey {
        case kind
        case message
    }

    static func client(_ error: ControlClientError, socket: String, timeout: Double) -> CLIFailure {
        switch error {
        case let .unreachable(code):
            CLIFailure(
                status: .unreachable,
                kind: "unreachable",
                message: "Kelpie is not reachable at \(socket) (\(String(cString: strerror(code)))). Start it with make run.",
            )
        case .timeout:
            CLIFailure(
                status: .timeout,
                kind: "timeout",
                message: "Kelpie did not answer within \(timeout) s. Its main thread may be blocked, run scripts/debug.sh sample.",
            )
        case .closed:
            CLIFailure(
                status: .protocolViolation,
                kind: "protocol",
                message: "Kelpie closed the connection without replying. It may have quit or crashed, run scripts/crash.sh.",
            )
        case let .protocolViolation(detail):
            CLIFailure(
                status: .protocolViolation,
                kind: "protocol",
                message: "Unexpected reply from Kelpie: \(detail). Rebuild with make run so the app and CLI match.",
            )
        }
    }

    static func app(_ reason: ControlFailure) -> CLIFailure {
        let message = switch reason {
        case let .unknownCommand(id): "Unknown command \(id.rawValue). List them with kelpie commands."
        case let .invalidArguments(detail): "Invalid arguments: \(detail)."
        case let .commandFailed(detail): "The command failed: \(detail)."
        case let .malformedRequest(detail): "Kelpie rejected the request: \(detail)."
        case .noWindow: "Kelpie has no visible window to capture."
        case .expired: "Kelpie was too busy and dropped the request. Check scripts/debug.sh sample."
        case .noTerminal: "Kelpie has no terminal to read. Open one with kelpie invoke terminal.new."
        case let .unknownTerminal(id): "Kelpie has no terminal \(id.rawValue). List them with kelpie state."
        case let .orchestratorOnly(request): "The orchestrator's socket does not answer \(request). It runs only what kelpie commands lists."
        }
        return CLIFailure(status: .appFailure, kind: "app", message: message)
    }

    static func screenshotWrite(path: String, reason: String) -> CLIFailure {
        CLIFailure(status: .localIO, kind: "localIO", message: "Could not write the screenshot to \(path): \(reason).")
    }
}
