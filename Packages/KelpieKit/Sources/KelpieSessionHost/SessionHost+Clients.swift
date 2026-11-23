import Darwin
import Foundation
import KelpieCore
import KelpieSession

/// The frames a client has not taken yet. A reader that falls behind queues thousands of small frames, so the queue keeps a
/// running size and steps past a sent frame, where summing and shifting the whole queue per frame cost the square of its length.
final class Client {
    let fd: Int32
    var role: SessionFrame.Role?
    var decoder = SessionFrameDecoder()
    private var frames: [[UInt8]] = []
    private var first = 0
    private var queued = 0
    var sent = 0
    var closeWhenFlushed = false
    var watchesWrite = false

    init(fd: Int32) {
        self.fd = fd
    }

    var backlog: Int {
        queued - sent
    }

    var next: [UInt8]? {
        first < frames.count ? frames[first] : nil
    }

    func append(_ more: [[UInt8]]) {
        frames += more
        queued += more.reduce(0) { $0 + $1.count }
    }

    func finishNext() {
        queued -= frames[first].count
        frames[first] = []
        first += 1
        sent = 0
        guard first == frames.count else { return }
        frames.removeAll(keepingCapacity: true)
        first = 0
    }

    /// Drops every frame not yet started, so the stream stays whole, and continues with a fresh snapshot.
    func replaceBacklog(with snapshot: [[UInt8]]) {
        frames = (sent > 0 ? [frames[first]] : []) + snapshot
        first = 0
        queued = frames.reduce(0) { $0 + $1.count }
    }

    func start(with snapshot: [[UInt8]]) {
        sent = 0
        replaceBacklog(with: snapshot)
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
            greet(client, role: role, cols: cols, rows: rows)
        case let .input(bytes):
            type(bytes, from: client)
        case let .resize(cols, rows):
            if client.fd == relay { resize(cols: cols, rows: rows) }
        case .end:
            if client.role == .relay || client.role == .control { beginEnd() }
        case let .report(report):
            guard client.role == .reporter else { return }
            apply(report)
            drop(client)
        case .answer, .steer:
            command(frame, from: client)
        case .output, .exited, .agent, .foreground:
            break
        }
    }

    private func greet(_ client: Client, role: SessionFrame.Role, cols: UInt16, rows: UInt16) {
        client.role = role
        if role == .relay { attach(client, cols: cols, rows: rows) }
        if role == .control { enqueue([SessionFrame.agent(agent).encoded, SessionFrame.foreground(foreground).encoded], to: client) }
    }

    /// Only the app answers and steers, never a reporter, since every program here can reach the socket.
    private func command(_ frame: SessionFrame, from client: Client) {
        guard client.role == .control else { return }
        if case let .answer(answer) = frame { self.answer(answer) }
        if case let .steer(steer) = frame { self.steer(steer) }
    }

    /// The app answers what its board showed, so the keys only go out while that same wait is open.
    private func answer(_ answer: AgentAnswer) {
        guard let next = agent?.after(answer, now: Date()) else { return }
        queueInput(answer.keys)
        setAgent(next)
    }

    /// The report socket is in the environment of every program here, so a reporter may not type.
    private func type(_ bytes: [UInt8], from client: Client) {
        guard client.role == .relay || client.role == .control else { return }
        if client.fd == relay, let agent { setAgent(agent.afterInput(bytes, now: Date())) }
        queueInput(bytes)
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
        client.start(with: snapshotFrames())
        flush(client)
        reportExit()
    }

    /// Over the limit, the backlog is replaced by a fresh snapshot, so a stalled relay catches up in one go.
    func enqueue(_ frames: [[UInt8]], to client: Client) {
        client.append(frames)
        if client.backlog > SessionHost.clientBufferLimit, client.fd == relay {
            client.replaceBacklog(with: snapshotFrames())
        }
        flush(client)
    }

    func flush(_ client: Client) {
        while let frame = client.next {
            do {
                client.sent = try SessionSocket.write(client.fd, frame, from: client.sent)
            } catch {
                return drop(client)
            }
            guard client.sent == frame.count else { return watchWrite(of: client, true) }
            client.finishNext()
        }
        watchWrite(of: client, false)
        if client.closeWhenFlushed { drop(client) }
    }

    /// Nearly every frame goes out whole, so the watch changes only when it must and not once per frame.
    private func watchWrite(of client: Client, _ enabled: Bool) {
        guard client.watchesWrite != enabled else { return }
        client.watchesWrite = enabled
        queue.watchWrite(client.fd, enabled: enabled)
    }

    /// Frames that arrived with a dropped client are still handled, so a drop can come twice.
    private func drop(_ client: Client) {
        guard clients[client.fd] === client else { return }
        close(client.fd)
        clients[client.fd] = nil
        if relay == client.fd {
            relay = nil
            if exitWhenFlushed { done = true }
        }
    }
}
