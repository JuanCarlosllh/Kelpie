import Darwin
import Foundation
import KelpieCore

/// The app side of one control connection. It follows a host that starts late, ends, or comes back under the same ID.
final class SessionChannel: @unchecked Sendable {
    private let path: String
    private let update: @Sendable (SessionUpdate) -> Void
    // Everything below is touched only on `queue`.
    private let queue = DispatchQueue(label: "dev.kelpie.session-channel")
    private var source: DispatchSourceRead?
    private var socket: Int32?
    private var decoder = SessionFrameDecoder()
    private var cancelled = false
    private var agent: AgentStatus??
    private var foreground: String??

    init(path: String, update: @escaping @Sendable (SessionUpdate) -> Void) {
        self.path = path
        self.update = update
    }

    func start() {
        queue.async { self.connect(until: ContinuousClock.now + Relay.startTimeout) }
    }

    func cancel() {
        queue.async {
            self.cancelled = true
            self.source?.cancel()
            self.source = nil
            self.socket = nil
        }
    }

    /// A frame for a host that is not connected is dropped, as the wait it answers cannot be checked.
    func send(_ frame: SessionFrame) {
        queue.async {
            guard let socket = self.socket else { return }
            _ = try? SessionSocket.write(socket, frame.encoded)
        }
    }

    /// The relay of a new tab starts its host after the app opened the tab, so the first connect may come early.
    private func connect(until deadline: ContinuousClock.Instant) {
        guard !cancelled else { return }
        guard let fd = try? SessionSocket.connect(path) else {
            if ContinuousClock.now < deadline {
                queue.asyncAfter(deadline: .now() + .milliseconds(100)) { self.connect(until: deadline) }
            }
            return
        }
        let hello = SessionFrame.hello(version: SessionFrame.version, role: .control, cols: 0, rows: 0)
        guard (try? SessionSocket.write(fd, hello.encoded)) != nil else {
            close(fd)
            return
        }
        SessionSocket.setNonBlocking(fd)
        decoder = SessionFrameDecoder()
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { self.read(fd) }
        source.setCancelHandler { close(fd) }
        self.source = source
        socket = fd
        source.resume()
    }

    private func read(_ fd: Int32) {
        var buffer = [UInt8](repeating: 0, count: 4096)
        let count = buffer.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, $0.count) }
        if count < 0, errno == EAGAIN || errno == EINTR { return }
        guard count > 0, let frames = try? decoder.feed(buffer[..<count]) else { return closed() }
        for frame in frames {
            switch frame {
            case let .agent(status): deliver(.agent(status))
            case let .foreground(name): deliver(.foreground(name))
            default: break
            }
        }
    }

    /// Each kind is delivered only when it changes, and a loss forgets both, so the reports of a reconnect restore them.
    private func deliver(_ next: SessionUpdate) {
        guard !cancelled else { return }
        switch next {
        case let .agent(status) where agent != .some(status): agent = status
        case let .foreground(name) where foreground != .some(name): foreground = name
        case .lost where agent != nil || foreground != nil: (agent, foreground) = (nil, nil)
        default: return
        }
        update(next)
    }

    /// A host that still runs answers the next hello with its status, so a dropped connection costs one `lost`.
    private func closed() {
        source?.cancel()
        source = nil
        socket = nil
        guard !cancelled else { return }
        deliver(.lost)
        connect(until: ContinuousClock.now + Relay.startTimeout)
    }
}
