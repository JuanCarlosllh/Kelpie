import Darwin
import KelpieCore
import KelpieSession

final class Client {
    let fd: Int32
    var role: SessionFrame.Role?
    var decoder = SessionFrameDecoder()
    var frames: [[UInt8]] = []
    var sent = 0
    var closeWhenFlushed = false

    init(fd: Int32) {
        self.fd = fd
    }

    var backlog: Int {
        frames.reduce(0) { $0 + $1.count } - sent
    }

    /// Drops every frame not yet started, so the stream stays whole, and continues with a fresh snapshot.
    func replaceBacklog(with snapshot: [[UInt8]]) {
        frames = (sent > 0 ? Array(frames.prefix(1)) : []) + snapshot
    }
}

extension HostLoop {
    func acceptClients() {
        while let fd = SessionSocket.accept(listener) {
            clients[fd] = Client(fd: fd)
            queue.watchRead(fd)
        }
    }

    func readClient(_ client: Client, buffer: inout [UInt8]) {
        let count = buffer.withUnsafeMutableBytes { read(client.fd, $0.baseAddress, $0.count) }
        if count < 0, errno == EAGAIN || errno == EINTR { return }
        guard count > 0 else { return drop(client) }
        do {
            for frame in try client.decoder.feed(buffer[..<count]) {
                handle(frame, from: client)
            }
        } catch {
            Log.sessions.notice("session client dropped: \(String(describing: error), privacy: .public)")
            drop(client)
        }
    }

    private func handle(_ frame: SessionFrame, from client: Client) {
        switch frame {
        case let .hello(_, role, cols, rows):
            client.role = role
            if role == .relay { attach(client, cols: cols, rows: rows) }
        case let .input(bytes):
            guard client.role != nil else { return }
            queueInput(bytes)
        case let .resize(cols, rows):
            if client.fd == relay { resize(cols: cols, rows: rows) }
        case .end:
            if client.role != nil { beginEnd() }
        case .output, .exited, .report, .agent:
            break
        }
    }

    /// A new relay replaces the old one, which is told to leave so it never fights for the session.
    private func attach(_ client: Client, cols: UInt16, rows: UInt16) {
        if let old = relay, old != client.fd, let previous = clients[old] {
            enqueue([SessionFrame.end.encoded], to: previous)
            previous.closeWhenFlushed = true
            flush(previous)
        }
        relay = client.fd
        resize(cols: cols, rows: rows)
        client.frames = snapshotFrames()
        client.sent = 0
        flush(client)
        reportExit()
    }

    /// Over the limit, the backlog is replaced by a fresh snapshot, so a stalled relay catches up in one go.
    func enqueue(_ frames: [[UInt8]], to client: Client) {
        client.frames += frames
        if client.backlog > SessionHost.clientBufferLimit, client.fd == relay {
            client.replaceBacklog(with: snapshotFrames())
        }
        flush(client)
    }

    func flush(_ client: Client) {
        while let frame = client.frames.first {
            do {
                client.sent = try SessionSocket.write(client.fd, frame, from: client.sent)
            } catch {
                return drop(client)
            }
            guard client.sent == frame.count else {
                queue.watchWrite(client.fd, enabled: true)
                return
            }
            client.frames.removeFirst()
            client.sent = 0
        }
        queue.watchWrite(client.fd, enabled: false)
        if client.closeWhenFlushed { drop(client) }
    }

    private func drop(_ client: Client) {
        close(client.fd)
        clients[client.fd] = nil
        if relay == client.fd {
            relay = nil
            if exitWhenFlushed { done = true }
        }
    }
}
