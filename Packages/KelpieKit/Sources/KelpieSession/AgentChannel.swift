import Darwin
import Foundation
import KelpieCore

/// The app side of one control connection. It follows a host that starts late, ends, or comes back under the same ID.
final class AgentChannel: @unchecked Sendable {
    private let path: String
    private let update: @Sendable (AgentStatus?) -> Void
    // Everything below is touched only on `queue`.
    private let queue = DispatchQueue(label: "dev.kelpie.agent-channel")
    private var source: DispatchSourceRead?
    private var decoder = SessionFrameDecoder()
    private var cancelled = false
    private var delivered: AgentStatus??

    init(path: String, update: @escaping @Sendable (AgentStatus?) -> Void) {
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
        source.resume()
    }

    private func read(_ fd: Int32) {
        var buffer = [UInt8](repeating: 0, count: 4096)
        let count = buffer.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, $0.count) }
        if count < 0, errno == EAGAIN || errno == EINTR { return }
        guard count > 0, let frames = try? decoder.feed(buffer[..<count]) else { return closed() }
        for case let .agent(status) in frames {
            deliver(status)
        }
    }

    /// The end of a host clears its agent twice, by the agent exit and by the close, and a reconnect repeats the status.
    private func deliver(_ status: AgentStatus?) {
        guard !cancelled, delivered != .some(status) else { return }
        delivered = .some(status)
        update(status)
    }

    /// A host that still runs answers the next hello with its status, so a dropped connection costs one nil.
    private func closed() {
        source?.cancel()
        source = nil
        guard !cancelled else { return }
        deliver(nil)
        connect(until: ContinuousClock.now + Relay.startTimeout)
    }
}
