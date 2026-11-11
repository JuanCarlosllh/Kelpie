import Darwin
import Foundation
import KelpieCore
import Synchronization

public enum ControlServerError: Error, Equatable {
    case alreadyRunning(path: String)
    case notASocket(path: String)
    case insecureDirectory(path: String)
    case system(operation: String, errno: Int32)
}

// @unchecked: stored properties are immutable or locked; the listener is only touched on `acceptQueue`.
public final class ControlServer: @unchecked Sendable {
    public static let connectionTimeout: Duration = .seconds(2)

    private let path: SocketPath
    private let inode: ino_t
    private let responder: any ControlResponding
    private let source: DispatchSourceRead
    private let acceptQueue = DispatchQueue(label: "dev.kelpie.control.accept")
    private let ioQueue = DispatchQueue(label: "dev.kelpie.control.io", attributes: .concurrent)
    private let inflight = DispatchGroup()
    private let open = Mutex(OpenRequests())

    private init(path: SocketPath, listener: Int32, inode: ino_t, responder: any ControlResponding) {
        self.path = path
        self.inode = inode
        self.responder = responder
        source = DispatchSource.makeReadSource(fileDescriptor: listener, queue: acceptQueue)
        source.setEventHandler { [weak self] in self?.acceptConnection(on: listener) }
        source.setCancelHandler { close(listener) }
        source.resume()
    }

    public static func start(at path: SocketPath, responder: any ControlResponding) throws(ControlServerError) -> ControlServer {
        try prepareDirectory(for: path)
        try evictStaleSocket(at: path)
        let listener = try listen(at: path)
        var info = stat()
        lstat(path.value, &info)
        Log.control.info("control server listening at \(path.value, privacy: .public)")
        return ControlServer(path: path, listener: listener, inode: info.st_ino, responder: responder)
    }

    public func shutdown() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            acceptQueue.async { [self] in
                source.cancel()
                for request in open.withLock({ $0.close() }) {
                    request.task.cancel()
                    request.departure.cancel()
                }
                if inflight.wait(timeout: .now() + .seconds(2)) == .timedOut {
                    Log.control.error("control server shut down with requests still in flight")
                }
                removeSocketIfStillOurs()
                continuation.resume()
            }
        }
    }

    private func acceptConnection(on listener: Int32) {
        let client = accept(listener, nil, nil)
        guard client >= 0 else { return }
        guard POSIXSocket.isSameUser(client) else {
            Log.control.warning("rejected control connection from another user")
            close(client)
            return
        }
        POSIXSocket.configure(client, timeout: Self.connectionTimeout)
        inflight.enter()
        ioQueue.async { self.serve(client) }
    }

    private func serve(_ client: Int32) {
        let receivedAt = ContinuousClock.now
        let request: ControlRequest
        do {
            let line = try POSIXSocket.readLine(client, maxBytes: LineCodec.maxRequestBytes)
            request = try LineCodec.decode(ControlRequest.self, from: line, maxBytes: LineCodec.maxRequestBytes)
        } catch SocketError.tooLong, LineCodecError.tooLong {
            reply(.failure(reason: .malformedRequest(reason: "request exceeds \(LineCodec.maxRequestBytes) bytes")), to: client)
            return
        } catch let LineCodecError.malformed(reason) {
            reply(.failure(reason: .malformedRequest(reason: reason)), to: client)
            return
        } catch {
            Log.control.error("dropped control connection: \(String(describing: error), privacy: .public)")
            finish(client)
            return
        }
        if request.staysOpen { return serveOpen(request, receivedAt: receivedAt, to: client) }
        Task { [responder] in
            let response = await responder.respond(to: request, receivedAt: receivedAt)
            ioQueue.async { self.reply(response, to: client) }
        }
    }

    /// The caller sends nothing after its request, so its socket turns readable only when it leaves, which ends the request.
    /// A shutdown closes it with no reply, because its response may need the main actor, which a quit can hold.
    private func serveOpen(_ request: ControlRequest, receivedAt: ContinuousClock.Instant, to client: Int32) {
        let id = UUID()
        let task = Task { [responder] in await responder.respond(to: request, receivedAt: receivedAt) }
        let departure = DispatchSource.makeReadSource(fileDescriptor: client, queue: ioQueue)
        let added = open.withLock { $0.add(OpenRequest(task: task, departure: departure), as: id) }
        departure.setEventHandler { [weak departure] in
            task.cancel()
            departure?.cancel()
        }
        departure.setCancelHandler { [responder] in
            guard !self.open.withLock({ $0.isClosing }) else { return self.finish(client) }
            Task {
                let response = await task.value
                self.open.withLock { $0.remove(id) }
                self.ioQueue.async {
                    guard !self.reply(response, to: client) else { return }
                    Task { await responder.undelivered(response) }
                }
            }
        }
        departure.resume()
        guard added else {
            task.cancel()
            return departure.cancel()
        }
        Task {
            _ = await task.value
            departure.cancel()
        }
    }

    @discardableResult
    private func reply(_ response: ControlResponse, to client: Int32) -> Bool {
        defer { finish(client) }
        do {
            try POSIXSocket.writeAll(client, LineCodec.encode(response))
            return true
        } catch {
            Log.control.error("control reply failed: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    private func finish(_ client: Int32) {
        close(client)
        inflight.leave()
    }

    private func removeSocketIfStillOurs() {
        var info = stat()
        guard lstat(path.value, &info) == 0, info.st_ino == inode else { return }
        unlink(path.value)
    }

    private static func prepareDirectory(for path: SocketPath) throws(ControlServerError) {
        let directory = (path.value as NSString).deletingLastPathComponent
        var info = stat()
        guard lstat(directory, &info) == 0 else {
            let error = errno
            guard error == ENOENT else { throw .system(operation: "stat \(directory)", errno: error) }
            guard mkdir(directory, 0o700) == 0 else { throw .system(operation: "mkdir \(directory)", errno: errno) }
            return
        }
        let isPrivateDirectory = info.st_mode & S_IFMT == S_IFDIR && info.st_uid == getuid() && info.st_mode & 0o077 == 0
        guard isPrivateDirectory else { throw .insecureDirectory(path: directory) }
    }

    private static func evictStaleSocket(at path: SocketPath) throws(ControlServerError) {
        var info = stat()
        guard lstat(path.value, &info) == 0 else {
            let error = errno
            guard error == ENOENT else { throw .system(operation: "stat \(path.value)", errno: error) }
            return
        }
        guard info.st_mode & S_IFMT == S_IFSOCK else { throw .notASocket(path: path.value) }
        switch POSIXSocket.probe(path) {
        case .listening: throw .alreadyRunning(path: path.value)
        case .refused: unlink(path.value)
        case let .failed(error): throw .system(operation: "connect \(path.value)", errno: error)
        }
    }

    private static func listen(at path: SocketPath) throws(ControlServerError) -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw .system(operation: "socket", errno: errno) }
        var address = POSIXSocket.address(for: path)
        guard POSIXSocket.bind(fd, to: &address) == 0 else {
            let error = errno
            close(fd)
            throw .system(operation: "bind \(path.value)", errno: error)
        }
        guard chmod(path.value, 0o600) == 0, Darwin.listen(fd, 16) == 0 else {
            let error = errno
            close(fd)
            unlink(path.value)
            throw .system(operation: "listen \(path.value)", errno: error)
        }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        return fd
    }
}

private struct OpenRequest {
    let task: Task<ControlResponse, Never>
    let departure: any DispatchSourceRead
}

private struct OpenRequests: ~Copyable {
    private var requests: [UUID: OpenRequest] = [:]
    private(set) var isClosing = false

    mutating func add(_ request: OpenRequest, as id: UUID) -> Bool {
        guard !isClosing else { return false }
        requests[id] = request
        return true
    }

    mutating func remove(_ id: UUID) {
        requests[id] = nil
    }

    mutating func close() -> [OpenRequest] {
        isClosing = true
        return Array(requests.values)
    }
}
