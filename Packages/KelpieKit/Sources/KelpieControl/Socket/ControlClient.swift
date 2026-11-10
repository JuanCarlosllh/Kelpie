import Darwin
import Foundation

public enum ControlClientError: Error, Equatable {
    case unreachable(errno: Int32)
    case timeout
    /// The app closed the connection without a reply, as one that quits or crashes does.
    case closed
    case protocolViolation(String)
}

public struct ControlClient: Sendable {
    public let path: SocketPath
    public let timeout: Duration

    public init(path: SocketPath, timeout: Duration) {
        self.path = path
        self.timeout = timeout
    }

    public func send(_ request: ControlRequest) throws(ControlClientError) -> ControlResponse {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw .unreachable(errno: errno) }
        defer { close(fd) }
        POSIXSocket.configure(fd, timeout: timeout)
        var address = POSIXSocket.address(for: path)
        guard POSIXSocket.connect(fd, to: &address) == 0 else { throw .unreachable(errno: errno) }
        guard POSIXSocket.isSameUser(fd) else { throw .unreachable(errno: EPERM) }

        do {
            try POSIXSocket.writeAll(fd, LineCodec.encode(request))
        } catch SocketError.timedOut {
            throw .timeout
        } catch {
            // The app may have rejected the request and replied before we finished writing.
        }

        let line: Data
        do {
            line = try POSIXSocket.readLine(fd, maxBytes: LineCodec.maxResponseBytes)
        } catch .timedOut {
            throw .timeout
        } catch .closed {
            throw .closed
        } catch {
            throw .protocolViolation(String(describing: error))
        }

        do {
            return try LineCodec.decode(ControlResponse.self, from: line, maxBytes: LineCodec.maxResponseBytes)
        } catch {
            throw .protocolViolation("undecodable response: \(error)")
        }
    }
}
