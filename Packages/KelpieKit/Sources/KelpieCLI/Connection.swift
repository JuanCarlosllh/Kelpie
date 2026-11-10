import ArgumentParser
import Foundation
import KelpieControl

struct Connection: ParsableArguments {
    @Option(help: "Control socket path. Defaults to KELPIE_SOCKET, then the per-variant path.")
    var socket: String?

    @Option(help: "Seconds to wait for a reply, 5 unless the command says otherwise.")
    var timeout: Double?

    func send(_ request: ControlRequest, defaultTimeout: Double = 5) -> ControlResponse {
        let path = resolvePath()
        let timeout = timeout ?? defaultTimeout
        let client = ControlClient(path: path, timeout: .milliseconds(Int(timeout * 1000)))
        let response: ControlResponse
        do {
            response = try client.send(request)
        } catch {
            Output.fail(.client(error, socket: path.value, timeout: timeout))
        }
        if case let .failure(reason) = response { Output.fail(.app(reason)) }
        return response
    }

    func attempt(_ request: ControlRequest, timeout: Duration) -> Result<ControlResponse, ControlClientError> {
        let client = ControlClient(path: resolvePath(), timeout: timeout)
        return Result { () throws(ControlClientError) in try client.send(request) }
    }

    func resolvePath() -> SocketPath {
        do {
            if let socket { return try SocketPath(socket) }
            return try SocketPath.resolve(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory(), variant: Self.variant)
        } catch {
            Output.fail(CLIFailure(status: .unreachable, kind: "socketPath", message: "The socket path is too long for macOS: \(error)."))
        }
    }

    private static var variant: BuildVariant {
        #if DEBUG
            .debug
        #else
            .release
        #endif
    }
}

func unexpected(_ response: ControlResponse) -> Never {
    Output.fail(.client(.protocolViolation("unexpected \(response)"), socket: "", timeout: 0))
}
